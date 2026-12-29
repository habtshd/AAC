import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import 'pro_subscription_page.dart';
import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/media_store.dart' as media_store;
import '../services/sentence_builder.dart';
import 'amharic_keyboard_dialog.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

enum CustomMediaPermissionType { camera, gallery, microphone }

typedef CustomPermissionChecker = Future<bool> Function(
  CustomMediaPermissionType type,
);
typedef CustomImagePickerCallback = Future<File?> Function(ImageSource source);
typedef CustomAudioImportCallback = Future<File?> Function(String language);
typedef CustomAudioDurationProber = Future<Duration?> Function(File file);

/// Caregiver category choices from Section 7B.
const List<({String slug, String label})> kCustomWordCategories = [
  (slug: 'responses', label: 'Responses'),
  (slug: 'requests_food', label: 'Requests > Food'),
  (slug: 'requests_drink', label: 'Requests > Drink'),
  (slug: 'requests_pain', label: 'Requests > Pain'),
  (slug: 'requests_animals', label: 'Requests > Animals'),
  (slug: 'requests_objects', label: 'Requests > Objects'),
  (slug: 'feelings', label: 'Feelings'),
  (slug: 'people', label: 'People'),
  (slug: 'places', label: 'Places'),
  (slug: 'things', label: 'Things'),
  (slug: 'actions', label: 'Actions'),
  (slug: 'phrases', label: 'Phrases'),
  (slug: 'favorites', label: 'Favorites'),
  (slug: kOwnPageCategory, label: 'Only where it was added'),
];

/// Caregiver grammar template choices from Section 7B.
const List<({String slug, String label})> kCustomWordTemplates = [
  (slug: 'request', label: 'Request (I want ...)'),
  (slug: 'need', label: 'Need (I need ...)'),
  (slug: 'action', label: 'Action (I want to ...)'),
  (slug: 'feeling', label: 'Feeling (I feel ...)'),
  (slug: 'pain', label: 'Pain (My ... hurts)'),
  (slug: 'place', label: 'Place (I want to go to ...)'),
  (slug: 'response', label: 'Response / speak as is'),
];

/// Add / Edit Custom Word screen implementing all rules in Section 7B
/// with zero icons (text buttons and symbols only).
class CustomWordFormScreen extends ConsumerStatefulWidget {
  const CustomWordFormScreen({
    super.key,
    this.existingTile,
    this.initialCategory = 'responses',
    this.isCategoryFolder = false,
    this.folderId,
    this.placeCategorySlug,
    this.checkPermissionOverride,
    this.pickImageOverride,
    this.processImageOverride,
    this.pickAudioFileOverride,
    this.probeAudioDurationOverride,
    this.audioRecorderOverride,
    this.mediaDirOverride,
    this.simulateStorageFull = false,
  });

  final CommunicationTile? existingTile;
  final String initialCategory;
  final bool isCategoryFolder;

  /// The My Tiles folder or the category page the new word is added from.
  final int? folderId;
  final String? placeCategorySlug;
  final CustomPermissionChecker? checkPermissionOverride;
  final CustomImagePickerCallback? pickImageOverride;
  final Future<String> Function(File file)? processImageOverride;
  final CustomAudioImportCallback? pickAudioFileOverride;
  final CustomAudioDurationProber? probeAudioDurationOverride;
  final AudioRecorder? audioRecorderOverride;
  final Directory? mediaDirOverride;
  final bool simulateStorageFull;

  @override
  ConsumerState<CustomWordFormScreen> createState() =>
      _CustomWordFormScreenState();
}

class _CustomWordFormScreenState extends ConsumerState<CustomWordFormScreen> {
  static const List<({String code, String name})> _languages = [
    (code: 'en', name: 'English'),
    (code: 'am', name: 'Amharic'),
    (code: 'om', name: 'Afaan Oromoo'),
    (code: 'ti', name: 'Tigrigna'),
  ];

  final SentenceBuilder _sentenceBuilder = const SentenceBuilder();
  final ImagePicker _imagePicker = ImagePicker();
  AudioRecorder? _ownedRecorder;

  late final Map<String, TextEditingController> _labelControllers;
  late final Map<String, TextEditingController> _overrideControllers;
  late final Map<String, String> _articles;
  late final Map<String, bool> _plurals;
  late final Map<String, String?> _audioPaths;
  final Map<String, String?> _audioErrors = {};

  final Set<String> _createdTempMediaPaths = <String>{};
  final Set<String> _replacedOriginalPaths = <String>{};

  String? _imagePath;
  String? _originalImagePath;
  String? _imageStatusMessage;
  late String _categorySlug;
  late String _templateType;
  late bool _isHidden;

  String? _recordingLang;
  int _recordSecondsLeft = 10;
  Timer? _recordTimer;
  String? _errorBanner;
  bool _saving = false;
  bool _uploadingImage = false;

  AudioRecorder get _recorder =>
      widget.audioRecorderOverride ?? (_ownedRecorder ??= AudioRecorder());

  bool get _isEditing => widget.existingTile != null;
  bool get _isCustomEdit => widget.existingTile?.customId != null;
  bool get _isCategoryFolderEdit =>
      widget.existingTile != null && widget.isCategoryFolder;
  bool get _isBuiltInEdit =>
      widget.existingTile != null && !_isCustomEdit && !widget.isCategoryFolder;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTile;
    _labelControllers = {
      'en': TextEditingController(text: t?.labelEn ?? ''),
      'am': TextEditingController(text: t?.labelAm ?? ''),
      'om': TextEditingController(text: t?.labelOm ?? ''),
      'ti': TextEditingController(text: t?.labelTi ?? ''),
    };
    _overrideControllers = {
      'en': TextEditingController(text: t?.sentenceOverrideFor('en') ?? ''),
      'am': TextEditingController(text: t?.sentenceOverrideFor('am') ?? ''),
      'om': TextEditingController(text: t?.sentenceOverrideFor('om') ?? ''),
      'ti': TextEditingController(text: t?.sentenceOverrideFor('ti') ?? ''),
    };
    _articles = {
      'en': _normArticle(t?.articleFor('en') ?? ''),
      'am': _normArticle(t?.articleFor('am') ?? ''),
      'om': _normArticle(t?.articleFor('om') ?? ''),
      'ti': _normArticle(t?.articleFor('ti') ?? ''),
    };
    _plurals = {
      'en': t?.isPluralFor('en') ?? false,
      'am': t?.isPluralFor('am') ?? false,
      'om': t?.isPluralFor('om') ?? false,
      'ti': t?.isPluralFor('ti') ?? false,
    };
    _audioPaths = {
      'en': t?.audioFor('en'),
      'am': t?.audioFor('am'),
      'om': t?.audioFor('om'),
      'ti': t?.audioFor('ti'),
    };
    _imagePath = t?.imagePath;
    _originalImagePath = t?.imagePath;

    final validCatSlugs = kCustomWordCategories.map((c) => c.slug).toSet();
    final rawCat = t?.communicatorCategory ?? widget.initialCategory;
    _categorySlug = validCatSlugs.contains(rawCat) ? rawCat : 'responses';

    _templateType = SentenceBuilder.normalizeTemplateType(
      t?.templateType ?? _defaultTemplateForCategory(_categorySlug),
    );
    _isHidden = t?.isHidden ?? false;

    for (final c in [..._labelControllers.values, ..._overrideControllers.values]) {
      c.addListener(_refreshPreview);
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _ownedRecorder?.dispose();
    for (final c in _labelControllers.values) {
      c.dispose();
    }
    for (final c in _overrideControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  static String _normArticle(String raw) {
    final clean = raw.trim().toLowerCase();
    return (clean == 'a' || clean == 'an' || clean == 'the') ? clean : '';
  }

  bool get _offersOwnPage =>
      widget.initialCategory == kOwnPageCategory ||
      widget.existingTile?.communicatorCategory == kOwnPageCategory;

  /// Puts a new word on the page it was added from.
  Future<void> _placeNewWord(String tileKey) async {
    final repo = ref.read(repositoryProvider);
    final folderId = widget.folderId;
    if (folderId != null) await repo.addTileToFolder(folderId, tileKey);
    final slug = widget.placeCategorySlug;
    if (slug == null || _categorySlug != kOwnPageCategory) return;
    final cat = (await repo.categories()).where((c) => c.slug == slug).firstOrNull;
    if (cat != null) await repo.setItemCategories(tileKey, [cat.id]);
  }

  static String _defaultTemplateForCategory(String cat) {
    switch (cat) {
      case 'requests_pain':
        return 'pain';
      case 'feelings':
        return 'feeling';
      case 'places':
        return 'place';
      case 'actions':
        return 'action';
      case 'responses':
      case 'phrases':
      case kOwnPageCategory:
        return 'response';
      default:
        return 'request';
    }
  }

  CustomWordInput _buildInput() {
    String? nonEmpty(String raw) {
      final t = raw.trim();
      return t.isEmpty ? null : t;
    }

    return CustomWordInput(
      labelEn: nonEmpty(_labelControllers['en']!.text),
      labelAm: nonEmpty(_labelControllers['am']!.text),
      labelOm: nonEmpty(_labelControllers['om']!.text),
      labelTi: nonEmpty(_labelControllers['ti']!.text),
      imagePath: _imagePath,
      audioEn: _audioPaths['en'],
      audioAm: _audioPaths['am'],
      audioOm: _audioPaths['om'],
      audioTi: _audioPaths['ti'],
      communicatorCategory: _categorySlug,
      templateType: _templateType,
      articleEn: _articles['en'] ?? '',
      articleAm: _articles['am'] ?? '',
      articleOm: _articles['om'] ?? '',
      articleTi: _articles['ti'] ?? '',
      isPluralEn: _plurals['en'] ?? false,
      isPluralAm: _plurals['am'] ?? false,
      isPluralOm: _plurals['om'] ?? false,
      isPluralTi: _plurals['ti'] ?? false,
      sentenceOverrideEn: nonEmpty(_overrideControllers['en']!.text),
      sentenceOverrideAm: nonEmpty(_overrideControllers['am']!.text),
      sentenceOverrideOm: nonEmpty(_overrideControllers['om']!.text),
      sentenceOverrideTi: nonEmpty(_overrideControllers['ti']!.text),
      isHidden: _isHidden,
    );
  }

  Future<bool> _ensurePermission(CustomMediaPermissionType type) async {
    if (widget.checkPermissionOverride != null) {
      return widget.checkPermissionOverride!(type);
    }
    if (kIsWeb) return true;
    try {
      switch (type) {
        case CustomMediaPermissionType.camera:
          final current = await Permission.camera.status;
          if (current.isGranted || current.isLimited) return true;
          final requested = await Permission.camera.request();
          return requested.isGranted || requested.isLimited;
        case CustomMediaPermissionType.gallery:
          // Android 13+ system photo picker works without legacy storage grants.
          final photos = await Permission.photos.status;
          if (photos.isGranted || photos.isLimited) return true;
          final requestedPhotos = await Permission.photos.request();
          if (requestedPhotos.isGranted || requestedPhotos.isLimited) {
            return true;
          }
          final storage = await Permission.storage.request();
          return storage.isGranted || storage.isLimited;
        case CustomMediaPermissionType.microphone:
          final current = await Permission.microphone.status;
          if (current.isGranted || current.isLimited) return true;
          final requested = await Permission.microphone.request();
          return requested.isGranted || requested.isLimited;
      }
    } catch (_) {
      return true;
    }
  }

  Future<void> _openEthiopicKeyboard(
    TextEditingController targetController,
    String title,
  ) async {
    final hc = ref.read(settingsProvider).highContrast;
    final result = await showEthiopicKeyboardModal(
      context,
      initialText: targetController.text,
      title: title,
      highContrast: hc,
    );
    if (result != null && mounted) {
      targetController.text = result;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_uploadingImage) return;
    setState(() {
      _imageStatusMessage = null;
      _errorBanner = null;
    });

    final permType = source == ImageSource.camera
        ? CustomMediaPermissionType.camera
        : CustomMediaPermissionType.gallery;
    final granted = await _ensurePermission(permType);
    if (!granted) {
      if (!mounted) return;
      setState(() {
        _imageStatusMessage = source == ImageSource.camera
            ? 'Camera permission is needed to take a photo. You can allow it in device Settings.'
            : 'Gallery permission is needed to choose an image. You can allow it in device Settings.';
      });
      return;
    }

    try {
      final String savedPath;
      if (widget.pickImageOverride != null) {
        final rawFile = await widget.pickImageOverride!(source);
        if (rawFile == null) return;
        if (mounted) {
          setState(() {
            _uploadingImage = true;
            _imageStatusMessage = 'Uploading image...';
          });
        }
        savedPath = widget.processImageOverride != null
            ? await widget.processImageOverride!(rawFile)
            : await media_store.processAndSaveSquareImage(
                rawFile,
                targetDirOverride: widget.mediaDirOverride,
                simulateStorageFull: widget.simulateStorageFull,
              );
      } else {
        final picked = await _imagePicker.pickImage(source: source);
        if (picked == null) return;
        if (mounted) {
          setState(() {
            _uploadingImage = true;
            _imageStatusMessage = 'Uploading image...';
          });
        }
        final bytes = await picked.readAsBytes();
        savedPath = await media_store.processAndSaveSquareImageBytes(
          bytes,
          targetDirOverride: widget.mediaDirOverride,
          simulateStorageFull: widget.simulateStorageFull,
        );
      }

      final prev = _imagePath;
      if (prev != null && prev != _originalImagePath && _createdTempMediaPaths.contains(prev)) {
        await media_store.deleteFile(prev);
        _createdTempMediaPaths.remove(prev);
      } else if (prev != null && prev == _originalImagePath) {
        _replacedOriginalPaths.add(prev);
      }
      _createdTempMediaPaths.add(savedPath);

      if (mounted) {
        setState(() {
          _imagePath = savedPath;
          _imageStatusMessage = 'Image saved (square, max 512px).';
        });
      }
    } on media_store.CustomMediaException catch (e) {
      if (mounted) setState(() => _imageStatusMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _imageStatusMessage = 'Could not load selected image.');
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _pickExistingSymbol() async {
    final lang = ref.read(settingsProvider).resolvedLanguage;
    final symbolCandidates =
        await ref.read(tileRepositoryProvider).getBuiltInSymbolCatalog(lang);

    if (!mounted) return;
    String query = '';
    final hc = ref.read(settingsProvider).highContrast;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cleanQ = query.trim().toLowerCase();
          final filtered = cleanQ.isEmpty
              ? symbolCandidates
              : symbolCandidates
                  .where(
                    (c) =>
                        c.label.toLowerCase().contains(cleanQ) ||
                        c.slug.toLowerCase().contains(cleanQ) ||
                        c.path.toLowerCase().contains(cleanQ),
                  )
                  .toList(growable: false);
          final dlgSurface = hc ? const Color(0xFF141414) : Colors.white;
          final dlgFill = hc ? const Color(0xFF1F1F1F) : const Color(0xFFF8FAFC);
          final dlgBorder = hc ? Colors.white54 : const Color(0xFFE2E8F0);
          final dlgText = hc ? Colors.white : const Color(0xFF0F172A);

          return AlertDialog(
            backgroundColor: dlgSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: dlgBorder),
            ),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            actionsPadding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            title: Text(
              'Pick Symbol',
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: dlgText,
              ),
            ),
            content: SizedBox(
              width: 440,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    key: const Key('symbol_picker_search_field'),
                    style: TextStyle(fontFamily: 'Menbere', color: dlgText),
                    decoration: InputDecoration(
                      hintText: 'Search symbols...',
                      isDense: true,
                      filled: true,
                      fillColor: dlgFill,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: dlgBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: dlgBorder),
                      ),
                    ),
                    onChanged: (v) => setDialogState(() => query = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: GridView.builder(
                      itemCount: filtered.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                      ),
                      itemBuilder: (_, i) {
                        final item = filtered[i];
                        return TextButton(
                          onPressed: () => Navigator.pop(ctx, item.path),
                          style: TextButton.styleFrom(
                            backgroundColor: dlgFill,
                            foregroundColor: dlgText,
                            padding: const EdgeInsets.all(6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: dlgBorder),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AacSymbol(
                                path: item.path,
                                slug: item.slug,
                                size: 42,
                                fallback: const SizedBox.shrink(),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 11,
                                  color: dlgText,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: TextStyle(fontFamily: 'Menbere', color: dlgText),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (picked != null && mounted) {
      if (_imagePath != null && _imagePath == _originalImagePath) {
        _replacedOriginalPaths.add(_imagePath!);
      }
      setState(() {
        _imagePath = picked;
        _imageStatusMessage = 'Using built-in symbol.';
      });
    }
  }

  Future<void> _removeImage() async {
    final prev = _imagePath;
    if (prev != null &&
        prev != _originalImagePath &&
        _createdTempMediaPaths.contains(prev)) {
      await media_store.deleteFile(prev);
      _createdTempMediaPaths.remove(prev);
    } else if (prev != null && prev == _originalImagePath) {
      _replacedOriginalPaths.add(prev);
    }
    if (mounted) {
      setState(() {
        _imagePath = null;
        _imageStatusMessage = null;
      });
    }
  }

  Future<void> _startRecording(String lang) async {
    setState(() {
      _audioErrors[lang] = null;
      _errorBanner = null;
    });

    final granted = await _ensurePermission(CustomMediaPermissionType.microphone);
    if (!granted) {
      if (mounted) {
        setState(() {
          _audioErrors[lang] =
              'Microphone permission is needed to record audio. TTS fallback stays active.';
        });
      }
      return;
    }

    try {
      if (widget.audioRecorderOverride != null) {
        final path = await media_store.newAudioPath(
          targetDirOverride: widget.mediaDirOverride,
        );
        await _recorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path,
        );
      } else {
        final hasRecPerm = await _recorder.hasPermission();
        if (!hasRecPerm) {
          if (mounted) {
            setState(() {
              _audioErrors[lang] =
                  'Microphone permission is needed to record audio. TTS fallback stays active.';
            });
          }
          return;
        }
        if (kIsWeb) {
          final supportsOpus =
              await _recorder.isEncoderSupported(AudioEncoder.opus);
          final encoder =
              supportsOpus ? AudioEncoder.opus : AudioEncoder.wav;
          await _recorder.start(
            RecordConfig(encoder: encoder),
            path: '',
          );
        } else {
          final supportsAac =
              await _recorder.isEncoderSupported(AudioEncoder.aacLc);
          final encoder =
              supportsAac ? AudioEncoder.aacLc : AudioEncoder.wav;
          final path = await media_store.newAudioPath(
            targetDirOverride: widget.mediaDirOverride,
            ext: encoder == AudioEncoder.wav ? '.wav' : '.m4a',
          );
          await _recorder.start(
            RecordConfig(encoder: encoder),
            path: path,
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _recordingLang = lang;
        _recordSecondsLeft = 10;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_recordSecondsLeft <= 1) {
          _stopRecording(lang);
        } else {
          setState(() => _recordSecondsLeft--);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _recordingLang = null;
          _audioErrors[lang] = 'Could not start recording on this device.';
        });
      }
    }
  }

  Future<void> _stopRecording(String lang) async {
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      final recordedPath = await _recorder.stop();
      if (!mounted) return;
      if (recordedPath == null || recordedPath.isEmpty) {
        setState(() {
          _recordingLang = null;
          _audioErrors[lang] = 'No audio was captured.';
        });
        return;
      }

      if (kIsWeb || media_store.isInlineOrBlobMedia(recordedPath)) {
        _assignLanguageAudio(lang, recordedPath);
        if (mounted) setState(() => _recordingLang = null);
        return;
      }

      final elapsed = Duration(seconds: (10 - _recordSecondsLeft).clamp(1, 10));
      final validated = await media_store.validateAndSaveAudioFile(
        File(recordedPath),
        duration: elapsed,
        targetDirOverride: widget.mediaDirOverride,
        simulateStorageFull: widget.simulateStorageFull,
      );
      _assignLanguageAudio(lang, validated);
      if (mounted) setState(() => _recordingLang = null);
    } on media_store.CustomMediaException catch (e) {
      if (mounted) {
        setState(() {
          _recordingLang = null;
          _audioErrors[lang] = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _recordingLang = null;
          _audioErrors[lang] = 'Could not save recording.';
        });
      }
    }
  }

  Future<void> _importAudio(String lang) async {
    setState(() {
      _audioErrors[lang] = null;
      _errorBanner = null;
    });
    try {
      if (widget.pickAudioFileOverride != null) {
        final file = await widget.pickAudioFileOverride!(lang);
        if (file == null) return;
        final duration = widget.probeAudioDurationOverride != null
            ? await widget.probeAudioDurationOverride!(file)
            : null;
        final savedPath = await media_store.validateAndSaveAudioFile(
          file,
          duration: duration,
          targetDirOverride: widget.mediaDirOverride,
          simulateStorageFull: widget.simulateStorageFull,
        );
        _assignLanguageAudio(lang, savedPath);
        return;
      }

      final path = await media_store.pickDeviceAudioFile();
      if (path == null || path.isEmpty) return;

      if (media_store.isInlineOrBlobMedia(path)) {
        _assignLanguageAudio(lang, path);
        return;
      }

      final file = File(path);
      final duration = widget.probeAudioDurationOverride != null
          ? await widget.probeAudioDurationOverride!(file)
          : null;

      final savedPath = await media_store.validateAndSaveAudioFile(
        file,
        duration: duration,
        targetDirOverride: widget.mediaDirOverride,
        simulateStorageFull: widget.simulateStorageFull,
      );
      _assignLanguageAudio(lang, savedPath);
    } on media_store.CustomMediaException catch (e) {
      if (mounted) setState(() => _audioErrors[lang] = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _audioErrors[lang] = 'Could not import audio file.');
      }
    }
  }

  void _assignLanguageAudio(String lang, String newPath) {
    final prev = _audioPaths[lang];
    final orig = widget.existingTile?.audioFor(lang);
    if (prev != null && prev != orig && _createdTempMediaPaths.contains(prev)) {
      unawaited(media_store.deleteFile(prev));
      _createdTempMediaPaths.remove(prev);
    } else if (prev != null && prev == orig) {
      _replacedOriginalPaths.add(prev);
    }
    _createdTempMediaPaths.add(newPath);
    if (mounted) {
      setState(() {
        _audioPaths[lang] = newPath;
        _audioErrors[lang] = null;
      });
    }
  }

  Future<void> _playAudioPreview(String lang) async {
    final path = _audioPaths[lang];
    if (path == null || path.isEmpty) return;
    await ref.read(audioServiceProvider).playSinglePath(
          path,
          displayLabel: _labelControllers[lang]!.text,
          languageOverride: lang,
        );
  }

  Future<void> _deleteAudio(String lang) async {
    final prev = _audioPaths[lang];
    final orig = widget.existingTile?.audioFor(lang);
    if (prev != null && prev != orig && _createdTempMediaPaths.contains(prev)) {
      await media_store.deleteFile(prev);
      _createdTempMediaPaths.remove(prev);
    } else if (prev != null && prev == orig) {
      _replacedOriginalPaths.add(prev);
    }
    if (mounted) {
      setState(() {
        _audioPaths[lang] = null;
        _audioErrors[lang] = null;
      });
    }
  }

  Future<void> _previewSpeak(String lang, CustomWordInput input) async {
    final previewTile = CommunicationTile(
      tileKey: 'preview_${lang}_${input.communicatorCategory}',
      slug: 'preview',
      labelEn: input.labelEn,
      labelAm: input.labelAm,
      labelOm: input.labelOm,
      labelTi: input.labelTi,
      imagePath: input.imagePath,
      audioByLang: {
        if (input.audioEn != null) 'en': input.audioEn!,
        if (input.audioAm != null) 'am': input.audioAm!,
        if (input.audioOm != null) 'om': input.audioOm!,
        if (input.audioTi != null) 'ti': input.audioTi!,
      },
      communicatorCategory: input.communicatorCategory,
      templateType: input.templateType,
      articleByLang: {
        'en': input.articleEn,
        'am': input.articleAm,
        'om': input.articleOm,
        'ti': input.articleTi,
      },
      isPluralByLang: {
        'en': input.isPluralEn,
        'am': input.isPluralAm,
        'om': input.isPluralOm,
        'ti': input.isPluralTi,
      },
      sentenceOverrideByLang: {
        if (input.sentenceOverrideEn != null) 'en': input.sentenceOverrideEn!,
        if (input.sentenceOverrideAm != null) 'am': input.sentenceOverrideAm!,
        if (input.sentenceOverrideOm != null) 'om': input.sentenceOverrideOm!,
        if (input.sentenceOverrideTi != null) 'ti': input.sentenceOverrideTi!,
      },
      isCustom: true,
    );
    await ref
        .read(communicatorSpeechServiceProvider)
        .speakTile(previewTile, languageOverride: lang);
  }

  Future<void> _save() async {
    if (_saving) return;
    final input = _buildInput();
    if (!input.hasAnyLabel) {
      setState(() {
        _errorBanner = 'Please enter a label in at least one language.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorBanner = null;
    });

    try {
      final tileRepo = ref.read(tileRepositoryProvider);
      if (_isCustomEdit) {
        await tileRepo.updateCustomWord(widget.existingTile!.customId!, input);
        for (final oldPath in _replacedOriginalPaths) {
          await media_store.deleteFile(oldPath);
        }
      } else if (_isEditing) {
        await tileRepo.saveTileOverride(widget.existingTile!.tileKey, input);
      } else {
        final newId = await tileRepo.addCustomWord(input);
        await _placeNewWord('custom:$newId');
        if (_categorySlug == 'favorites') {
          await tileRepo.toggleFavorite('custom:$newId');
        }
        for (final oldPath in _replacedOriginalPaths) {
          await media_store.deleteFile(oldPath);
        }
      }

      if (mounted && Navigator.of(context).canPop()) {
        Navigator.pop(context, true);
      }
    } on FreeTierLimitException {
      if (mounted) {
        await openProUpgradePage(
          context,
          requestedFeature: 'Unlimited words and photos',
        );
      }
    } on ArgumentError catch (e) {
      if (mounted) {
        setState(() => _errorBanner = e.message?.toString() ?? 'Invalid input.');
      }
    } on FileSystemException {
      if (mounted) {
        setState(() {
          _errorBanner =
              'Device storage is full. Could not save custom word changes.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorBanner = 'Could not save word: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetToDefault() async {
    if (_saving || widget.existingTile == null || _isCustomEdit) return;
    setState(() {
      _saving = true;
      _errorBanner = null;
    });
    try {
      for (final tempPath in _createdTempMediaPaths) {
        await media_store.deleteFile(tempPath);
      }
      await ref
          .read(tileRepositoryProvider)
          .resetTileOverride(widget.existingTile!.tileKey);
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorBanner = 'Could not reset tile: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancel() async {
    for (final tempPath in _createdTempMediaPaths) {
      await media_store.deleteFile(tempPath);
    }
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final hc = settings.highContrast;
    final bg = hc ? Colors.black : const Color(0xFFF4F6FA);
    final surface = hc ? const Color(0xFF141414) : Colors.white;
    final fieldFill = hc ? const Color(0xFF1F1F1F) : const Color(0xFFF8FAFC);
    final tonalBg = hc ? const Color(0xFF242424) : const Color(0xFFF1F5F9);
    final textColor = hc ? Colors.white : const Color(0xFF0F172A);
    final mutedColor = CommunicatorPalette.mutedText(highContrast: hc);
    final borderColor = hc ? Colors.white54 : const Color(0xFFE2E8F0);
    final accent = hc ? Colors.white : const Color(0xFF1565C0);
    final accentFg = hc ? Colors.black : Colors.white;
    final dangerBg = hc ? const Color(0xFF3A1212) : const Color(0xFFFEF2F2);
    final dangerFg = hc ? const Color(0xFFFF8A80) : const Color(0xFFC62828);
    final dangerBorder =
        hc ? const Color(0xFFFF8A80) : const Color(0xFFFECACA);

    final input = _buildInput();
    final previews = _sentenceBuilder.previewAllLanguages(input);

    InputDecoration fieldDecoration(String label) {
      return InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontFamily: 'Menbere',
          fontSize: 13,
          color: mutedColor,
        ),
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
      );
    }

    Widget chipBtn({
      Key? key,
      required String label,
      required VoidCallback? onPressed,
      bool destructive = false,
      bool primary = false,
    }) {
      final btnBg = primary
          ? accent
          : (destructive ? dangerBg : tonalBg);
      final btnFg = primary
          ? accentFg
          : (destructive ? dangerFg : textColor);
      final btnSide = primary
          ? accent
          : (destructive ? dangerBorder : borderColor);
      return TextButton(
        key: key,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: btnBg,
          foregroundColor: btnFg,
          minimumSize: const Size(0, 38),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: btnSide),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: onPressed == null ? mutedColor : btnFg,
          ),
        ),
      );
    }

    Widget sectionCard({
      required String title,
      String? badge,
      required List<Widget> children,
    }) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: hc ? 1.5 : 1),
          boxShadow: hc
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x080F172A),
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tonalBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: mutedColor,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
    }

    Widget buildLabelField(({String code, String name}) lang) {
      final field = TextField(
        key: Key('custom_label_${lang.code}'),
        controller: _labelControllers[lang.code],
        style: TextStyle(
          fontFamily: 'Menbere',
          fontSize: 14,
          color: textColor,
        ),
        decoration: fieldDecoration(lang.name),
      );
      if (lang.code != 'am' && lang.code != 'ti') return field;
      return Row(
        children: [
          Expanded(child: field),
          const SizedBox(width: 6),
          chipBtn(
            key: Key('ethiopic_kb_label_${lang.code}'),
            label: 'Kb',
            onPressed: () => _openEthiopicKeyboard(
              _labelControllers[lang.code]!,
              '${lang.name} Keyboard',
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: surface,
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        chipBtn(
                          key: const Key('custom_word_cancel_btn'),
                          label: 'Cancel',
                          onPressed: _cancel,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _isCategoryFolderEdit
                                ? 'Edit Category'
                                : (_isBuiltInEdit
                                    ? 'Edit Tile'
                                    : (_isCustomEdit
                                        ? 'Edit Word'
                                        : 'Add Word')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ),
                        if (widget.existingTile != null &&
                            !_isCustomEdit &&
                            widget.existingTile!.hasOverride) ...[
                          chipBtn(
                            key: const Key('custom_word_reset_button'),
                            label: 'Reset',
                            onPressed: _saving ? null : _resetToDefault,
                          ),
                          const SizedBox(width: 8),
                        ],
                        FilledButton(
                          key: const Key('custom_word_save_button'),
                          onPressed: _saving ? null : _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: accentFg,
                            minimumSize: const Size(76, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Save',
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_errorBanner != null)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Container(
                    key: const Key('custom_word_error_banner'),
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: dangerBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: dangerBorder),
                    ),
                    child: Text(
                      _errorBanner!,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 13,
                        color: dangerFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        sectionCard(
                          title: _isCategoryFolderEdit
                              ? 'Category Names'
                              : 'Labels',
                          badge: _isCategoryFolderEdit
                              ? 'All languages'
                              : '1+ required',
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                if (constraints.maxWidth >= 520) {
                                  return Column(
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: buildLabelField(
                                              _languages[0],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: buildLabelField(
                                              _languages[1],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: buildLabelField(
                                              _languages[2],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: buildLabelField(
                                              _languages[3],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    for (int i = 0; i < _languages.length; i++)
                                      Padding(
                                        padding: EdgeInsets.only(
                                          bottom:
                                              i < _languages.length - 1 ? 10 : 0,
                                        ),
                                        child: buildLabelField(_languages[i]),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                        sectionCard(
                          title: 'Picture',
                          badge: '512px square',
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: fieldFill,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: _uploadingImage
                                      ? const SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 3,
                                          ),
                                        )
                                      : ((_imagePath != null &&
                                              _imagePath!.isNotEmpty)
                                          ? AacSymbol(
                                              path: _imagePath,
                                              slug: 'custom_preview',
                                              size: 58,
                                              fallback: const SizedBox.shrink(),
                                            )
                                          : Text(
                                              'None',
                                              style: TextStyle(
                                                fontFamily: 'Menbere',
                                                fontSize: 12,
                                                color: mutedColor,
                                              ),
                                            )),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      chipBtn(
                                        key: const Key(
                                          'custom_image_gallery_btn',
                                        ),
                                        label: _uploadingImage
                                            ? 'Uploading...'
                                            : 'Gallery',
                                        onPressed: _uploadingImage
                                            ? null
                                            : () =>
                                                _pickImage(ImageSource.gallery),
                                      ),
                                      chipBtn(
                                        key: const Key(
                                          'custom_image_camera_btn',
                                        ),
                                        label: 'Camera',
                                        onPressed: _uploadingImage
                                            ? null
                                            : () =>
                                                _pickImage(ImageSource.camera),
                                      ),
                                      chipBtn(
                                        key: const Key(
                                          'custom_image_symbol_btn',
                                        ),
                                        label: 'Symbol',
                                        onPressed: _uploadingImage
                                            ? null
                                            : _pickExistingSymbol,
                                      ),
                                      if (_imagePath != null)
                                        chipBtn(
                                          key: const Key(
                                            'custom_image_remove_btn',
                                          ),
                                          label: 'Remove',
                                          destructive: true,
                                          onPressed: _removeImage,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (_imageStatusMessage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _imageStatusMessage!,
                                key: const Key('custom_image_status_text'),
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (!widget.isCategoryFolder)
                          sectionCard(
                            title: 'Voice & Audio',
                            badge: 'Optional · 10s',
                            children: [
                              for (int i = 0; i < _languages.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 18,
                                    thickness: 1,
                                    color: borderColor,
                                  ),
                                Builder(
                                  builder: (context) {
                                    final lang = _languages[i];
                                    final hasAudio =
                                        _audioPaths[lang.code] != null;
                                    final isRec = _recordingLang == lang.code;
                                    final statusBg = hasAudio
                                        ? (hc
                                            ? const Color(0xFF14331C)
                                            : const Color(0xFFECFDF5))
                                        : tonalBg;
                                    final statusFg = hasAudio
                                        ? (hc
                                            ? const Color(0xFF86EFAC)
                                            : const Color(0xFF15803D))
                                        : mutedColor;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                lang.name,
                                                style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: textColor,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusBg,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                hasAudio ? 'Recorded' : 'TTS',
                                                key: Key(
                                                  'custom_audio_status_${lang.code}',
                                                ),
                                                style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: statusFg,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (isRec) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            'Recording... ${10 - _recordSecondsLeft + 1}s / 10s',
                                            key: Key(
                                              'custom_audio_recording_indicator_${lang.code}',
                                            ),
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: 12,
                                              color: dangerFg,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            if (isRec)
                                              chipBtn(
                                                key: Key(
                                                  'custom_audio_stop_${lang.code}',
                                                ),
                                                label: 'Stop',
                                                destructive: true,
                                                onPressed: () =>
                                                    _stopRecording(lang.code),
                                              )
                                            else
                                              chipBtn(
                                                key: Key(
                                                  hasAudio
                                                      ? 'custom_audio_rerecord_${lang.code}'
                                                      : 'custom_audio_record_${lang.code}',
                                                ),
                                                label: hasAudio
                                                    ? 'Re-record'
                                                    : 'Record',
                                                onPressed:
                                                    _recordingLang == null
                                                        ? () => _startRecording(
                                                              lang.code,
                                                            )
                                                        : null,
                                              ),
                                            if (hasAudio)
                                              chipBtn(
                                                key: Key(
                                                  'custom_audio_play_${lang.code}',
                                                ),
                                                label: 'Play',
                                                onPressed: () =>
                                                    _playAudioPreview(
                                                      lang.code,
                                                    ),
                                              ),
                                            chipBtn(
                                              key: Key(
                                                'custom_audio_import_${lang.code}',
                                              ),
                                              label: 'Import',
                                              onPressed: () =>
                                                  _importAudio(lang.code),
                                            ),
                                            if (hasAudio)
                                              chipBtn(
                                                key: Key(
                                                  'custom_audio_delete_${lang.code}',
                                                ),
                                                label: 'Delete',
                                                destructive: true,
                                                onPressed: () =>
                                                    _deleteAudio(lang.code),
                                              ),
                                          ],
                                        ),
                                        if (_audioErrors[lang.code] !=
                                            null) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            _audioErrors[lang.code]!,
                                            key: Key(
                                              'custom_audio_error_${lang.code}',
                                            ),
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: 12,
                                              color: dangerFg,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        if (widget.existingTile == null || _isCustomEdit)
                          sectionCard(
                            title: 'Category',
                            children: [
                              DropdownButtonFormField<String>(
                                key: const Key('custom_category_dropdown'),
                                initialValue: _categorySlug,
                                dropdownColor: surface,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 14,
                                  color: textColor,
                                ),
                                icon: Text(
                                  '▾',
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    color: mutedColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                decoration: fieldDecoration('Category'),
                                items: [
                                  for (final c in kCustomWordCategories)
                                    if (c.slug != kOwnPageCategory ||
                                        _offersOwnPage)
                                    DropdownMenuItem(
                                      value: c.slug,
                                      child: Text(
                                        c.label,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v == null) return;
                                  setState(() {
                                    _categorySlug = v;
                                    if (!_isEditing) {
                                      _templateType =
                                          _defaultTemplateForCategory(v);
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        if (!widget.isCategoryFolder)
                          sectionCard(
                            title: 'Grammar & Preview',
                            children: [
                              DropdownButtonFormField<String>(
                                key: const Key('custom_template_dropdown'),
                                initialValue: _templateType,
                                dropdownColor: surface,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: 14,
                                  color: textColor,
                                ),
                                icon: Text(
                                  '▾',
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    color: mutedColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                decoration:
                                    fieldDecoration('Sentence Template'),
                                items: [
                                  for (final t in kCustomWordTemplates)
                                    DropdownMenuItem(
                                      value: t.slug,
                                      child: Text(
                                        t.label,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _templateType = v);
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              for (int i = 0; i < _languages.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 18,
                                    thickness: 1,
                                    color: borderColor,
                                  ),
                                Builder(
                                  builder: (context) {
                                    final lang = _languages[i];
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                lang.name,
                                                style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: textColor,
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 104,
                                              child: DropdownButtonFormField<
                                                  String>(
                                                key: Key(
                                                  'custom_article_${lang.code}',
                                                ),
                                                initialValue:
                                                    _articles[lang.code],
                                                isExpanded: true,
                                                dropdownColor: surface,
                                                style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  fontSize: 13,
                                                  color: textColor,
                                                ),
                                                icon: Text(
                                                  '▾',
                                                  style: TextStyle(
                                                    fontFamily: 'Menbere',
                                                    color: mutedColor,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                decoration:
                                                    fieldDecoration('Article'),
                                                items: const [
                                                  DropdownMenuItem(
                                                    value: '',
                                                    child: Text('none'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'a',
                                                    child: Text('a'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'an',
                                                    child: Text('an'),
                                                  ),
                                                  DropdownMenuItem(
                                                    value: 'the',
                                                    child: Text('the'),
                                                  ),
                                                ],
                                                onChanged: (v) => setState(
                                                  () => _articles[lang.code] =
                                                      v ?? '',
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Checkbox(
                                                  key: Key(
                                                    'custom_plural_${lang.code}',
                                                  ),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  value:
                                                      _plurals[lang.code] ??
                                                          false,
                                                  onChanged: (v) => setState(
                                                    () => _plurals[lang.code] =
                                                        v ?? false,
                                                  ),
                                                ),
                                                Text(
                                                  'Plural',
                                                  style: TextStyle(
                                                    fontFamily: 'Menbere',
                                                    fontSize: 13,
                                                    color: textColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        TextField(
                                          key: Key(
                                            'custom_override_${lang.code}',
                                          ),
                                          controller:
                                              _overrideControllers[lang.code],
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontSize: 13.5,
                                            color: textColor,
                                          ),
                                          decoration: fieldDecoration(
                                            'Custom sentence override (optional)',
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: fieldFill,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Preview: ${previews[lang.code]?.text ?? ''}',
                                                  key: Key(
                                                    'custom_preview_text_${lang.code}',
                                                  ),
                                                  style: TextStyle(
                                                    fontFamily: 'Menbere',
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: textColor,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              chipBtn(
                                                key: Key(
                                                  'custom_preview_play_${lang.code}',
                                                ),
                                                label: 'Play',
                                                primary: true,
                                                onPressed: () => _previewSpeak(
                                                  lang.code,
                                                  input,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
