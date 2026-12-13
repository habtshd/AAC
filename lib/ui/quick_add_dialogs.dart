import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/asset_registry.dart';
import '../services/audio_service.dart';
import '../services/media_store.dart' as media_store;
import 'caregiver_asset_picker.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

Future<String?> _pickAndSaveImageFile() async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  return media_store.processAndSaveSquareImageBytes(bytes);
}

String _displayBasename(String? path, {required String emptyLabel}) {
  if (path == null || path.trim().isEmpty) return emptyLabel;
  if (path.startsWith('data:')) return 'Uploaded media';
  final normalized = path.replaceAll('\\', '/');
  final idx = normalized.lastIndexOf('/');
  return idx >= 0 && idx + 1 < normalized.length
      ? normalized.substring(idx + 1)
      : path;
}

/// Immediate dialog to add a Hub / Folder with image from the current screen.
Future<bool?> showQuickAddFolderDialog(
  BuildContext context, {
  required Repository repository,
  required AssetRegistry registry,
  required String language,
  required bool highContrast,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _QuickAddNameAndImageDialog(
      dialogKey: const Key('quick_add_folder_dialog'),
      title: language == 'am' ? 'አዲስ ማህደር' : 'New Hub / Folder',
      subtitle: language == 'am'
          ? 'ስም እና ምስል ያክሉ'
          : 'Add a name and picture',
      fieldLabel: language == 'am' ? 'የማህደር ስም' : 'Hub / Folder Name',
      initialImage: 'symbols/all_core.png',
      slugHint: 'folder',
      language: language,
      highContrast: highContrast,
      registry: registry,
      onSave: (name, imagePath) async {
        final existing = await repository.getFolders(includeHidden: true);
        await repository.saveFolder(
          CommunicationFolder(
            nameAm: name,
            nameEn: name,
            iconPath: imagePath,
            sortOrder: existing.length,
            isVisible: true,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      },
    ),
  );
}

/// Immediate dialog to add a Category with image under [intention].
Future<bool?> showQuickAddCategoryDialog(
  BuildContext context, {
  required Repository repository,
  required AssetRegistry registry,
  required CommunicationIntention intention,
  required String language,
  required bool highContrast,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _QuickAddNameAndImageDialog(
      dialogKey: const Key('quick_add_category_dialog'),
      title: language == 'am' ? 'አዲስ ምድብ' : 'New Category',
      subtitle: language == 'am'
          ? 'ስም እና ምስል ያክሉ'
          : 'Add a name and picture',
      fieldLabel: language == 'am' ? 'የምድብ ስም' : 'Category Name',
      initialImage: 'symbols/happy.png',
      slugHint: 'custom_cat',
      language: language,
      highContrast: highContrast,
      registry: registry,
      onSave: (name, imagePath) async {
        final existing = await repository.getCategoriesForIntention(
          intention.key,
          includeHidden: true,
        );
        await repository.saveCategory(
          Category(
            id: 0,
            slug: '',
            nameAm: name,
            nameEn: name,
            color: CommunicatorPalette.neutralColor,
            sortOrder: existing.length,
            icon: imagePath,
          ),
          intention: intention.key,
        );
      },
    ),
  );
}

/// Immediate dialog to add a Sentence / Tile with image and audio right in the active place.
Future<bool?> showQuickAddSentenceDialog(
  BuildContext context, {
  required Repository repository,
  required AssetRegistry registry,
  required AudioService audioService,
  required String defaultCategory,
  required String language,
  required bool highContrast,
  CommunicationIntention? intention,
  String? intentionCategorySlug,
  int? folderId,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _QuickAddSentenceDialog(
      repository: repository,
      registry: registry,
      audioService: audioService,
      defaultCategory: defaultCategory,
      language: language,
      highContrast: highContrast,
      intention: intention,
      intentionCategorySlug: intentionCategorySlug,
      folderId: folderId,
    ),
  );
}

class _QuickAddShell extends StatelessWidget {
  const _QuickAddShell({
    required this.dialogKey,
    required this.title,
    required this.subtitle,
    required this.highContrast,
    required this.language,
    required this.saving,
    required this.error,
    required this.onCancel,
    required this.onSave,
    required this.children,
  });

  final Key dialogKey;
  final String title;
  final String subtitle;
  final bool highContrast;
  final String language;
  final bool saving;
  final String? error;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isAm = language == 'am';
    final bgColor = highContrast ? const Color(0xFF111827) : Colors.white;
    final titleColor = highContrast ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor =
        highContrast ? Colors.white70 : const Color(0xFF64748B);
    final cancelBorder =
        highContrast ? Colors.white54 : const Color(0xFFCBD5E1);
    final saveBg = highContrast ? Colors.white : const Color(0xFF111827);
    final saveFg = highContrast ? Colors.black : Colors.white;

    return Dialog(
      key: dialogKey,
      backgroundColor: bgColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: highContrast
            ? const BorderSide(color: Colors.white54, width: 1.5)
            : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: subtitleColor,
                ),
              ),
              const SizedBox(height: 16),
              ...children,
              if (error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: highContrast
                        ? const Color(0xFF450A0A)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFCA5A5),
                    ),
                  ),
                  child: Text(
                    error!,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      color: highContrast
                          ? const Color(0xFFFECACA)
                          : const Color(0xFFB91C1C),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('quick_add_cancel_btn'),
                      onPressed: saving ? null : onCancel,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: titleColor,
                        side: BorderSide(color: cancelBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isAm ? 'ተው' : 'Cancel',
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('quick_add_save_btn'),
                      onPressed: saving ? null : onSave,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: saveBg,
                        foregroundColor: saveFg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          saving
                              ? (isAm ? 'በማስቀመጥ ላይ...' : 'Saving...')
                              : (isAm ? 'አስቀምጥ' : 'Save'),
                          style: const TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAddTextField extends StatelessWidget {
  const _QuickAddTextField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.highContrast,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final fillColor =
        highContrast ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC);
    final borderColor =
        highContrast ? Colors.white54 : const Color(0xFFE2E8F0);
    final focusColor = highContrast ? Colors.white : const Color(0xFF111827);
    final textColor = highContrast ? Colors.white : const Color(0xFF0F172A);
    final labelColor = highContrast ? Colors.white70 : const Color(0xFF475569);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: labelColor,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const Key('quick_add_text_field'),
          controller: controller,
          autofocus: true,
          style: TextStyle(
            fontFamily: 'Menbere',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 14.5,
              color: highContrast ? Colors.white38 : const Color(0xFF94A3B8),
            ),
            filled: true,
            fillColor: fillColor,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: focusColor, width: 1.8),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickAddImageSection extends StatelessWidget {
  const _QuickAddImageSection({
    required this.imagePath,
    required this.slugHint,
    required this.highContrast,
    required this.registry,
    required this.language,
    required this.onSelected,
    required this.onError,
  });

  final String? imagePath;
  final String slugHint;
  final bool highContrast;
  final AssetRegistry registry;
  final String language;
  final ValueChanged<String> onSelected;
  final ValueChanged<String> onError;

  @override
  Widget build(BuildContext context) {
    final isAm = language == 'am';
    final cardBg =
        highContrast ? const Color(0xFF1F2937) : const Color(0xFFF4F7FB);
    final cardBorder =
        highContrast ? Colors.white38 : const Color(0xFFE2E8F0);
    final previewBg = highContrast ? const Color(0xFF0F172A) : Colors.white;
    final fgColor = highContrast ? Colors.white : const Color(0xFF0F172A);
    final mutedColor = highContrast ? Colors.white70 : const Color(0xFF64748B);
    final hasImage = imagePath != null && imagePath!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: previewBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cardBorder),
            ),
            child: Center(
              child: AacSymbol(path: imagePath, slug: slugHint, size: 64),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _displayBasename(
              imagePath,
              emptyLabel: isAm ? 'ምስል አልተመረጠም' : 'No image selected',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: hasImage ? fgColor : mutedColor,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_upload_image_btn'),
                  label: isAm ? 'ምስል ጫን' : 'Upload Photo',
                  highContrast: highContrast,
                  onPressed: () async {
                    try {
                      final saved = await _pickAndSaveImageFile();
                      if (saved != null) onSelected(saved);
                    } catch (e) {
                      onError(
                        isAm ? 'ምስል መጫን አልተቻለም: $e' : 'Image upload failed: $e',
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_choose_image_btn'),
                  label: isAm ? 'ምስል ምረጥ' : 'Choose Symbol',
                  highContrast: highContrast,
                  onPressed: () async {
                    final picked = await showExistingImagePicker(
                      context,
                      registry: registry,
                      currentPath: imagePath,
                      highContrast: highContrast,
                    );
                    if (picked != null) onSelected(picked);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickAddSegmentButton extends StatelessWidget {
  const _QuickAddSegmentButton({
    required this.buttonKey,
    required this.label,
    required this.highContrast,
    required this.onPressed,
    this.activeDanger = false,
  });

  final Key buttonKey;
  final String label;
  final bool highContrast;
  final VoidCallback? onPressed;
  final bool activeDanger;

  @override
  Widget build(BuildContext context) {
    final bgColor = activeDanger
        ? const Color(0xFFFEE2E2)
        : (highContrast ? const Color(0xFF111827) : Colors.white);
    final fgColor = activeDanger
        ? const Color(0xFFB91C1C)
        : (highContrast ? Colors.white : const Color(0xFF1E293B));
    final borderColor = activeDanger
        ? const Color(0xFFF87171)
        : (highContrast ? Colors.white54 : const Color(0xFFCBD5E1));

    return OutlinedButton(
      key: buttonKey,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        backgroundColor: bgColor,
        foregroundColor: fgColor,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: 'Menbere',
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _QuickAddNameAndImageDialog extends StatefulWidget {
  const _QuickAddNameAndImageDialog({
    required this.dialogKey,
    required this.title,
    required this.subtitle,
    required this.fieldLabel,
    required this.initialImage,
    required this.slugHint,
    required this.language,
    required this.highContrast,
    required this.registry,
    required this.onSave,
  });

  final Key dialogKey;
  final String title;
  final String subtitle;
  final String fieldLabel;
  final String initialImage;
  final String slugHint;
  final String language;
  final bool highContrast;
  final AssetRegistry registry;
  final Future<void> Function(String name, String? imagePath) onSave;

  @override
  State<_QuickAddNameAndImageDialog> createState() =>
      _QuickAddNameAndImageDialogState();
}

class _QuickAddNameAndImageDialogState
    extends State<_QuickAddNameAndImageDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  late String? _imagePath = widget.initialImage;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final isAm = widget.language == 'am';
    final text = _nameCtrl.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = isAm ? 'እባክዎ ስም ያስገቡ።' : 'Please enter a name.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(text, _imagePath);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAm = widget.language == 'am';
    return _QuickAddShell(
      dialogKey: widget.dialogKey,
      title: widget.title,
      subtitle: widget.subtitle,
      highContrast: widget.highContrast,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(false),
      onSave: _handleSave,
      children: [
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: widget.slugHint,
          highContrast: widget.highContrast,
          registry: widget.registry,
          language: widget.language,
          onSelected: (path) => setState(() {
            _imagePath = path;
            _error = null;
          }),
          onError: (msg) => setState(() => _error = msg),
        ),
        const SizedBox(height: 14),
        _QuickAddTextField(
          controller: _nameCtrl,
          label: widget.fieldLabel,
          hint: isAm ? 'እዚህ ይጻፉ...' : 'Type here...',
          highContrast: widget.highContrast,
        ),
      ],
    );
  }
}

class _QuickAddSentenceDialog extends StatefulWidget {
  const _QuickAddSentenceDialog({
    required this.repository,
    required this.registry,
    required this.audioService,
    required this.defaultCategory,
    required this.language,
    required this.highContrast,
    this.intention,
    this.intentionCategorySlug,
    this.folderId,
  });

  final Repository repository;
  final AssetRegistry registry;
  final AudioService audioService;
  final String defaultCategory;
  final String language;
  final bool highContrast;
  final CommunicationIntention? intention;
  final String? intentionCategorySlug;
  final int? folderId;

  @override
  State<_QuickAddSentenceDialog> createState() =>
      _QuickAddSentenceDialogState();
}

class _QuickAddSentenceDialogState extends State<_QuickAddSentenceDialog> {
  final TextEditingController _textCtrl = TextEditingController();
  AudioRecorder? _recorder;
  String? _imagePath;
  String? _audioPath;
  bool _recording = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _textCtrl.dispose();
    final rec = _recorder;
    if (rec != null) {
      rec.dispose();
    }
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    final isAm = widget.language == 'am';
    final recorder = _recorder ??= AudioRecorder();
    if (_recording) {
      try {
        final recordedPath = await recorder.stop();
        if (!mounted) return;
        setState(() {
          _recording = false;
          if (recordedPath != null && recordedPath.trim().isNotEmpty) {
            _audioPath = recordedPath;
            _error = null;
          }
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _recording = false;
          _error = isAm ? 'መቅዳት አልተቻለም: $e' : 'Recording failed: $e';
        });
      }
      return;
    }

    try {
      final permitted = await recorder.hasPermission();
      if (!permitted) {
        if (!mounted) return;
        setState(() {
          _error = isAm
              ? 'ድምፅ ለመቅዳት የማይክሮፎን ፈቃድ ያስፈልጋል።'
              : 'Microphone permission is required to record audio.';
        });
        return;
      }
      if (kIsWeb) {
        final supportsOpus =
            await recorder.isEncoderSupported(AudioEncoder.opus);
        await recorder.start(
          RecordConfig(
            encoder: supportsOpus ? AudioEncoder.opus : AudioEncoder.wav,
          ),
          path: '',
        );
      } else {
        final supportsAac =
            await recorder.isEncoderSupported(AudioEncoder.aacLc);
        final encoder = supportsAac ? AudioEncoder.aacLc : AudioEncoder.wav;
        final path = await media_store.newAudioPath(
          ext: encoder == AudioEncoder.wav ? '.wav' : '.m4a',
        );
        await recorder.start(RecordConfig(encoder: encoder), path: path);
      }
      if (!mounted) return;
      setState(() {
        _recording = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _error = isAm ? 'መቅዳት አልተቻለም: $e' : 'Recording failed: $e';
      });
    }
  }

  Future<void> _save() async {
    final isAm = widget.language == 'am';
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = isAm
            ? 'እባክዎ ቃል ወይም ዓረፍተ ነገር ያስገቡ።'
            : 'Please enter a sentence or word.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final templateType = (widget.defaultCategory == 'responses' ||
              widget.defaultCategory == 'phrases' ||
              widget.intention == CommunicationIntention.greeting ||
              widget.intention == CommunicationIntention.response)
          ? 'response'
          : 'request';
      final id = await widget.repository.saveCustomWord(
        CustomWordInput(
          labelAm: text,
          labelEn: text,
          labelOm: text,
          labelTi: text,
          sentenceOverrideAm: text,
          sentenceOverrideEn: text,
          sentenceOverrideOm: text,
          sentenceOverrideTi: text,
          imagePath: _imagePath,
          audioAm: _audioPath,
          audioEn: _audioPath,
          audioOm: _audioPath,
          audioTi: _audioPath,
          communicatorCategory: widget.defaultCategory,
          templateType: templateType,
        ),
      );
      final tileKey = 'custom:$id';

      final catSlug = widget.intentionCategorySlug;
      if (catSlug != null && catSlug.isNotEmpty) {
        final cats = await widget.repository.categories();
        final match = cats.where((c) => c.slug == catSlug).firstOrNull;
        if (match != null) {
          await widget.repository.setItemCategories(tileKey, [match.id]);
        }
      }

      if (widget.intention != null) {
        await widget.repository.saveContextExpression(
          ContextExpression(
            tileKey: tileKey,
            intention: widget.intention!.key,
            textAm: text,
            textEn: text,
            textOm: text,
            textTi: text,
            audioAm: _audioPath,
            audioEn: _audioPath,
            audioOm: _audioPath,
            audioTi: _audioPath,
            isCustomOverride: true,
          ),
        );
      }

      if (widget.folderId != null) {
        await widget.repository.addTileToFolder(widget.folderId!, tileKey);
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAm = widget.language == 'am';
    final hc = widget.highContrast;
    final audioCardBg =
        hc ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC);
    final audioCardBorder = hc ? Colors.white38 : const Color(0xFFE2E8F0);
    final labelColor = hc ? Colors.white70 : const Color(0xFF475569);
    final hasAudio = _audioPath != null && _audioPath!.trim().isNotEmpty;

    final badgeBg = _recording
        ? const Color(0xFFFEE2E2)
        : (hasAudio
            ? const Color(0xFFD1FAE5)
            : (hc ? const Color(0xFF334155) : const Color(0xFFE2E8F0)));
    final badgeFg = _recording
        ? const Color(0xFFB91C1C)
        : (hasAudio
            ? const Color(0xFF065F46)
            : (hc ? Colors.white70 : const Color(0xFF475569)));
    final badgeText = _recording
        ? (isAm ? 'በመቅዳት ላይ...' : 'Recording...')
        : _displayBasename(
            _audioPath,
            emptyLabel: isAm ? 'TTS ድምፅ' : 'Uses TTS',
          );

    return _QuickAddShell(
      dialogKey: const Key('quick_add_sentence_dialog'),
      title: isAm ? 'አዲስ ቃል / ዓረፍተ ነገር' : 'New Sentence / Tile',
      subtitle: isAm
          ? 'ምስል፣ ጽሑፍ እና ድምፅ ያክሉ'
          : 'Add picture, text & voice',
      highContrast: hc,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(false),
      onSave: _save,
      children: [
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: 'custom_sentence',
          highContrast: hc,
          registry: widget.registry,
          language: widget.language,
          onSelected: (path) => setState(() {
            _imagePath = path;
            _error = null;
          }),
          onError: (msg) => setState(() => _error = msg),
        ),
        const SizedBox(height: 14),
        _QuickAddTextField(
          controller: _textCtrl,
          label: isAm ? 'ቃል ወይም ዓረፍተ ነገር' : 'Word or Sentence',
          hint: isAm ? 'ለምሳሌ፡ ቦርሳ እፈልጋለሁ' : 'e.g. I want water',
          highContrast: hc,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: audioCardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: audioCardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    isAm ? 'ድምፅ' : 'Audio',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: labelColor,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badgeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickAddSegmentButton(
                      buttonKey: const Key('quick_add_record_audio_btn'),
                      label: _recording
                          ? (isAm ? 'አቁም' : 'Stop')
                          : (isAm ? 'ቅዳ' : 'Record'),
                      activeDanger: _recording,
                      highContrast: hc,
                      onPressed: _saving ? null : _toggleRecording,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _QuickAddSegmentButton(
                      buttonKey: const Key('quick_add_upload_audio_btn'),
                      label: isAm ? 'ጫን' : 'Upload',
                      highContrast: hc,
                      onPressed: _saving
                          ? null
                          : () async {
                              try {
                                final picked =
                                    await media_store.pickDeviceAudioFile();
                                if (picked != null && mounted) {
                                  setState(() {
                                    _audioPath = picked;
                                    _error = null;
                                  });
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() => _error = '$e');
                                }
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _QuickAddSegmentButton(
                      buttonKey: const Key('quick_add_library_audio_btn'),
                      label: isAm ? 'ካለው' : 'Library',
                      highContrast: hc,
                      onPressed: _saving
                          ? null
                          : () async {
                              final picked = await showExistingAudioPicker(
                                context,
                                registry: widget.registry,
                                audioService: widget.audioService,
                                language: widget.language,
                                currentPath: _audioPath,
                                highContrast: hc,
                              );
                              if (picked != null && mounted) {
                                setState(() {
                                  _audioPath = picked;
                                  _error = null;
                                });
                              }
                            },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
