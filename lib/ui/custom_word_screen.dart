import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../data/models.dart';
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
  (slug: 'feelings', label: 'Feelings'),
  (slug: 'people', label: 'People'),
  (slug: 'places', label: 'Places'),
  (slug: 'things', label: 'Things'),
  (slug: 'actions', label: 'Actions'),
  (slug: 'phrases', label: 'Phrases'),
  (slug: 'favorites', label: 'Favorites'),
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
    (code: 'en', name: 'English (en)'),
    (code: 'am', name: 'Amharic (am)'),
    (code: 'om', name: 'Afaan Oromoo (om)'),
    (code: 'ti', name: 'Tigrigna (ti)'),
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

  AudioRecorder get _recorder =>
      widget.audioRecorderOverride ?? (_ownedRecorder ??= AudioRecorder());

  bool get _isEditing => widget.existingTile?.customId != null;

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
    try {
      final Permission permission;
      switch (type) {
        case CustomMediaPermissionType.camera:
          permission = Permission.camera;
          break;
        case CustomMediaPermissionType.gallery:
          permission = Permission.photos;
          break;
        case CustomMediaPermissionType.microphone:
          permission = Permission.microphone;
          break;
      }
      final current = await permission.status;
      if (current.isGranted || current.isLimited) return true;
      final requested = await permission.request();
      return requested.isGranted || requested.isLimited;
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
      File? rawFile;
      if (widget.pickImageOverride != null) {
        rawFile = await widget.pickImageOverride!(source);
      } else {
        final picked = await _imagePicker.pickImage(source: source);
        if (picked != null) rawFile = File(picked.path);
      }
      if (rawFile == null) return;

      final savedPath = widget.processImageOverride != null
          ? await widget.processImageOverride!(rawFile)
          : await media_store.processAndSaveSquareImage(
              rawFile,
              targetDirOverride: widget.mediaDirOverride,
              simulateStorageFull: widget.simulateStorageFull,
            );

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
    }
  }

  Future<void> _pickExistingSymbol() async {
    final tiles = await ref.read(tileRepositoryProvider).getTilesForCategory('responses');
    final allCategories = [
      'responses',
      'requests_food',
      'requests_drink',
      'requests_pain',
      'feelings',
      'people',
      'places',
      'things',
      'actions',
    ];
    final seenSymbols = <String>{};
    final symbolCandidates = <({String path, String slug, String label})>[];
    final lang = ref.read(settingsProvider).resolvedLanguage;

    Future<void> collect(List<CommunicationTile> list) async {
      for (final t in list) {
        final img = t.imagePath?.trim();
        if (img != null &&
            img.isNotEmpty &&
            !t.placeholderSymbol &&
            img.startsWith('symbols/') &&
            seenSymbols.add(img)) {
          symbolCandidates.add((
            path: img,
            slug: t.slug,
            label: t.displayLabel(lang),
          ));
        }
      }
    }

    await collect(tiles);
    for (final cat in allCategories.skip(1)) {
      final more =
          await ref.read(tileRepositoryProvider).getTilesForCategory(cat);
      await collect(more);
    }

    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Pick Existing Symbol',
          style: TextStyle(fontFamily: 'Menbere'),
        ),
        content: SizedBox(
          width: 420,
          height: 340,
          child: GridView.builder(
            itemCount: symbolCandidates.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (_, i) {
              final item = symbolCandidates[i];
              return OutlinedButton(
                onPressed: () => Navigator.pop(ctx, item.path),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.all(6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AacSymbol(
                      path: item.path,
                      slug: item.slug,
                      size: 44,
                      fallback: const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(fontFamily: 'Menbere')),
          ),
        ],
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
      final path =
          await media_store.newAudioPath(targetDirOverride: widget.mediaDirOverride);
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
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
      File? file;
      if (widget.pickAudioFileOverride != null) {
        file = await widget.pickAudioFileOverride!(lang);
      } else {
        final path = await media_store.pickDeviceAudioFile();
        if (path != null && path.isNotEmpty) file = File(path);
      }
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
      if (_isEditing) {
        await tileRepo.updateCustomWord(widget.existingTile!.customId!, input);
      } else {
        final newId = await tileRepo.addCustomWord(input);
        if (_categorySlug == 'favorites') {
          await tileRepo.toggleFavorite('custom:$newId');
        }
      }

      for (final oldPath in _replacedOriginalPaths) {
        await media_store.deleteFile(oldPath);
      }

      if (mounted && Navigator.of(context).canPop()) {
        Navigator.pop(context, true);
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
    final bg = CommunicatorPalette.scaffoldBackground(highContrast: hc);
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final borderColor = hc ? Colors.white54 : const Color(0xFFD5DCE6);

    final input = _buildInput();
    final previews = _sentenceBuilder.previewAllLanguages(input);

    Widget sectionCard({required String title, required List<Widget> children}) {
      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: hc ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      OutlinedButton(
                        key: const Key('custom_word_cancel_btn'),
                        onPressed: _cancel,
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _isEditing ? 'Edit Custom Word' : 'Add Custom Word',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      FilledButton(
                        key: const Key('custom_word_save_button'),
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              hc ? Colors.white : const Color(0xFF111827),
                          foregroundColor: hc ? Colors.black : Colors.white,
                          minimumSize: const Size(88, 44),
                        ),
                        child: const Text(
                          'Save',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_errorBanner != null)
                  Container(
                    key: const Key('custom_word_error_banner'),
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFC62828)),
                    ),
                    child: Text(
                      _errorBanner!,
                      style: const TextStyle(
                        fontFamily: 'Menbere',
                        color: Color(0xFF7F1D1D),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                      sectionCard(
                        title: '1. Word Labels (at least one language required)',
                        children: [
                          for (final lang in _languages) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: Key('custom_label_${lang.code}'),
                                    controller: _labelControllers[lang.code],
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      color: textColor,
                                    ),
                                    decoration: InputDecoration(
                                      labelText: lang.name,
                                      border: const OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                if (lang.code == 'am' || lang.code == 'ti') ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    key: Key('ethiopic_kb_label_${lang.code}'),
                                    onPressed: () => _openEthiopicKeyboard(
                                      _labelControllers[lang.code]!,
                                      '${lang.name} Keyboard',
                                    ),
                                    child: Text(
                                      'Ethiopic Keyboard',
                                      style: TextStyle(
                                        fontFamily: 'Menbere',
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                      sectionCard(
                        title: '2. Picture (square, max 512px)',
                        children: [
                          if (_imagePath != null && _imagePath!.isNotEmpty) ...[
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: borderColor),
                                ),
                                child: AacSymbol(
                                  path: _imagePath,
                                  slug: 'custom_preview',
                                  size: 96,
                                  fallback: const SizedBox.shrink(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                key: const Key('custom_image_gallery_btn'),
                                onPressed: () => _pickImage(ImageSource.gallery),
                                child: Text('Gallery',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              OutlinedButton(
                                key: const Key('custom_image_camera_btn'),
                                onPressed: () => _pickImage(ImageSource.camera),
                                child: Text('Camera',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              OutlinedButton(
                                key: const Key('custom_image_symbol_btn'),
                                onPressed: _pickExistingSymbol,
                                child: Text('Pick Symbol',
                                    style: TextStyle(
                                        fontFamily: 'Menbere', color: textColor)),
                              ),
                              if (_imagePath != null)
                                OutlinedButton(
                                  key: const Key('custom_image_remove_btn'),
                                  onPressed: _removeImage,
                                  child: Text('Remove Image',
                                      style: TextStyle(
                                          fontFamily: 'Menbere',
                                          color: textColor)),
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
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                      sectionCard(
                        title: '3. Audio per Language (max 10s, optional TTS fallback)',
                        children: [
                          for (final lang in _languages) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          lang.name,
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _audioPaths[lang.code] != null
                                            ? 'Recorded'
                                            : 'No recording (TTS fallback)',
                                        key: Key('custom_audio_status_${lang.code}'),
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 12,
                                          color: CommunicatorPalette.mutedText(
                                              highContrast: hc),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_recordingLang == lang.code) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Recording... ${10 - _recordSecondsLeft + 1}s / 10s',
                                      key: Key(
                                          'custom_audio_recording_indicator_${lang.code}'),
                                      style: const TextStyle(
                                        fontFamily: 'Menbere',
                                        color: Color(0xFFC62828),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (_recordingLang == lang.code)
                                        OutlinedButton(
                                          key: Key('custom_audio_stop_${lang.code}'),
                                          onPressed: () => _stopRecording(lang.code),
                                          child: Text('Stop',
                                              style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  color: textColor)),
                                        )
                                      else
                                        OutlinedButton(
                                          key: Key(_audioPaths[lang.code] == null
                                              ? 'custom_audio_record_${lang.code}'
                                              : 'custom_audio_rerecord_${lang.code}'),
                                          onPressed: _recordingLang == null
                                              ? () => _startRecording(lang.code)
                                              : null,
                                          child: Text(
                                            _audioPaths[lang.code] == null
                                                ? 'Record'
                                                : 'Re-record',
                                            style: TextStyle(
                                                fontFamily: 'Menbere',
                                                color: textColor),
                                          ),
                                        ),
                                      if (_audioPaths[lang.code] != null)
                                        OutlinedButton(
                                          key: Key('custom_audio_play_${lang.code}'),
                                          onPressed: () =>
                                              _playAudioPreview(lang.code),
                                          child: Text('Play Preview',
                                              style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  color: textColor)),
                                        ),
                                      OutlinedButton(
                                        key: Key('custom_audio_import_${lang.code}'),
                                        onPressed: () => _importAudio(lang.code),
                                        child: Text('Import Audio',
                                            style: TextStyle(
                                                fontFamily: 'Menbere',
                                                color: textColor)),
                                      ),
                                      if (_audioPaths[lang.code] != null)
                                        OutlinedButton(
                                          key: Key(
                                              'custom_audio_delete_${lang.code}'),
                                          onPressed: () => _deleteAudio(lang.code),
                                          child: Text('Delete',
                                              style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  color: textColor)),
                                        ),
                                    ],
                                  ),
                                  if (_audioErrors[lang.code] != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      _audioErrors[lang.code]!,
                                      key: Key('custom_audio_error_${lang.code}'),
                                      style: const TextStyle(
                                        fontFamily: 'Menbere',
                                        color: Color(0xFFC62828),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      sectionCard(
                        title: '4. Category',
                        children: [
                          DropdownButtonFormField<String>(
                            key: const Key('custom_category_dropdown'),
                            initialValue: _categorySlug,
                            icon: Text(
                              'v',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final c in kCustomWordCategories)
                                DropdownMenuItem(
                                  value: c.slug,
                                  child: Text(
                                    c.label,
                                    style: const TextStyle(fontFamily: 'Menbere'),
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                _categorySlug = v;
                                if (!_isEditing) {
                                  _templateType = _defaultTemplateForCategory(v);
                                }
                              });
                            },
                          ),
                        ],
                      ),
                      sectionCard(
                        title: '5. Grammar & Sentence Preview',
                        children: [
                          DropdownButtonFormField<String>(
                            key: const Key('custom_template_dropdown'),
                            initialValue: _templateType,
                            icon: Text(
                              'v',
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Template Type',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final t in kCustomWordTemplates)
                                DropdownMenuItem(
                                  value: t.slug,
                                  child: Text(
                                    t.label,
                                    style: const TextStyle(fontFamily: 'Menbere'),
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _templateType = v);
                            },
                          ),
                          const SizedBox(height: 12),
                          for (final lang in _languages) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          lang.name,
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 140,
                                        child: DropdownButtonFormField<String>(
                                          key: Key('custom_article_${lang.code}'),
                                          initialValue: _articles[lang.code],
                                          isExpanded: true,
                                          icon: Text(
                                            'v',
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              color: textColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: 'Article',
                                            isDense: true,
                                            border: OutlineInputBorder(),
                                          ),
                                          items: const [
                                            DropdownMenuItem(value: '', child: Text('none')),
                                            DropdownMenuItem(value: 'a', child: Text('a')),
                                            DropdownMenuItem(value: 'an', child: Text('an')),
                                            DropdownMenuItem(value: 'the', child: Text('the')),
                                          ],
                                          onChanged: (v) => setState(
                                            () => _articles[lang.code] = v ?? '',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Checkbox(
                                            key: Key('custom_plural_${lang.code}'),
                                            value: _plurals[lang.code] ?? false,
                                            onChanged: (v) => setState(
                                              () => _plurals[lang.code] = v ?? false,
                                            ),
                                          ),
                                          Text('Plural',
                                              style: TextStyle(
                                                  fontFamily: 'Menbere',
                                                  color: textColor)),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    key: Key('custom_override_${lang.code}'),
                                    controller: _overrideControllers[lang.code],
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      color: textColor,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Sentence override (optional)',
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Preview: ${previews[lang.code]?.text ?? ''}',
                                          key: Key(
                                              'custom_preview_text_${lang.code}'),
                                          style: TextStyle(
                                            fontFamily: 'Menbere',
                                            fontWeight: FontWeight.w600,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                      OutlinedButton(
                                        key: Key(
                                            'custom_preview_play_${lang.code}'),
                                        onPressed: () =>
                                            _previewSpeak(lang.code, input),
                                        child: Text('Play',
                                            style: TextStyle(
                                                fontFamily: 'Menbere',
                                                color: textColor)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
