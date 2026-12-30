import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/tile_repository.dart';
import '../services/asset_registry.dart';
import '../services/audio_service.dart';
import '../services/media_store.dart' as media_store;
import '../services/shared_library_service.dart';
import 'caregiver_asset_picker.dart';
import 'communicator_responsive.dart';
import 'pro_subscription_page.dart';
import 'shared_library_dialog.dart';
import 'symbol_widget.dart';
import 'communicator_widgets.dart';

/// Optional test override for photo upload in [_QuickAddImageSection].
@visibleForTesting
Future<String?> Function(VoidCallback onFileSelected)?
    quickAddUploadImageOverride;

Future<String?> _pickAndSaveImageFile({
  VoidCallback? onFileSelected,
}) async {
  if (quickAddUploadImageOverride != null) {
    return quickAddUploadImageOverride!(onFileSelected ?? () {});
  }
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null) return null;
  onFileSelected?.call();
  final bytes = await picked.readAsBytes();
  return media_store.processAndSaveSquareImageBytes(bytes);
}

String _intentionBadgeLabel(CommunicationIntention intention, String language) {
  const isAm = kUiLanguage == 'am';
  return switch (intention) {
    CommunicationIntention.greeting => isAm ? 'ሰላምታ' : 'Greeting',
    CommunicationIntention.response => isAm ? 'መልስ' : 'Response',
    CommunicationIntention.request => isAm ? 'ፍላጎት' : 'Request',
    CommunicationIntention.question => isAm ? 'ጥያቄ' : 'Question',
    CommunicationIntention.preference => isAm ? 'ምርጫ' : 'Preference',
  };
}

String _displayBasename(String? path, {required String emptyLabel}) {
  if (path == null || path.trim().isEmpty) return emptyLabel;
  if (path.startsWith('data:') || path.startsWith('/api/media/')) {
    return 'Uploaded media';
  }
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
}) async {
  if (FreeTierLimits.limited &&
      (await repository.getFolders(includeHidden: true)).length >=
          FreeTierLimits.maxFolders) {
    if (context.mounted) {
      await openProUpgradePage(
        context,
        requestedFeature: 'Unlimited folders',
      );
    }
    return false;
  }
  if (!context.mounted) return false;
  return showDialog<bool>(
    context: context,
    builder: (_) => _QuickAddNameAndImageDialog(
      dialogKey: const Key('quick_add_folder_dialog'),
      title: kUiLanguage == 'am' ? 'አዲስ ማህደር' : 'New Hub / Folder',
      subtitle: kUiLanguage == 'am'
          ? 'ስም እና ምስል ያክሉ'
          : 'Add a name and picture',
      fieldLabel: kUiLanguage == 'am' ? 'የማህደር ስም' : 'Hub / Folder Name',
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
}) async {
  if (FreeTierLimits.limited &&
      (await repository.categories())
              .where((c) => c.slug.startsWith('custom_cat'))
              .length >=
          FreeTierLimits.maxCategories) {
    if (context.mounted) {
      await openProUpgradePage(
        context,
        requestedFeature: 'Unlimited categories',
      );
    }
    return false;
  }
  if (!context.mounted) return false;
  return showDialog<bool>(
    context: context,
    builder: (_) => _QuickAddNameAndImageDialog(
      dialogKey: const Key('quick_add_category_dialog'),
      title: kUiLanguage == 'am' ? 'አዲስ ምድብ' : 'New Category',
      subtitle: kUiLanguage == 'am'
          ? 'ስም እና ምስል ያክሉ'
          : 'Add a name and picture',
      fieldLabel: kUiLanguage == 'am' ? 'የምድብ ስም' : 'Category Name',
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
}) async {
  if (FreeTierLimits.limited &&
      (await repository.allItems()).where((i) => i.isCustom).length >=
          FreeTierLimits.maxCustomTiles) {
    if (context.mounted) {
      await openProUpgradePage(
        context,
        requestedFeature: 'Unlimited words and photos',
      );
    }
    return false;
  }
  if (!context.mounted) return false;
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
    const isAm = kUiLanguage == 'am';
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
      insetPadding: const EdgeInsets.fromLTRB(20, 24, 20, 90),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: highContrast
            ? const BorderSide(color: Colors.white54, width: 1.5)
            : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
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
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...children,
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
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
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
              child: Row(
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
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isAm ? 'ተው' : 'Cancel',
                          style: TextStyle(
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
            ),
          ],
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

class _QuickAddImageSection extends StatefulWidget {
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
  State<_QuickAddImageSection> createState() => _QuickAddImageSectionState();
}

class _QuickAddImageSectionState extends State<_QuickAddImageSection> {
  bool _uploading = false;

  Future<void> _handleUpload() async {
    if (_uploading) return;
    const isAm = kUiLanguage == 'am';
    try {
      final saved = await _pickAndSaveImageFile(
        onFileSelected: () {
          if (mounted) setState(() => _uploading = true);
        },
      );
      if (!mounted) return;
      if (saved != null) widget.onSelected(saved);
    } catch (e) {
      if (!mounted) return;
      widget.onError(
        isAm ? 'ምስል መጫን አልተቻለም: $e' : 'Image upload failed: $e',
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const isAm = kUiLanguage == 'am';
    final cardBg = widget.highContrast
        ? const Color(0xFF1F2937)
        : const Color(0xFFF4F7FB);
    final cardBorder =
        widget.highContrast ? Colors.white38 : const Color(0xFFE2E8F0);
    final previewBg =
        widget.highContrast ? const Color(0xFF0F172A) : Colors.white;
    final fgColor =
        widget.highContrast ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        widget.highContrast ? Colors.white70 : const Color(0xFF64748B);
    final hasImage =
        widget.imagePath != null && widget.imagePath!.trim().isNotEmpty;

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
              child: _uploading
                  ? SizedBox(
                      key: const Key('image_uploading_indicator'),
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3.2,
                        color: fgColor,
                      ),
                    )
                  : AacSymbol(
                      path: widget.imagePath,
                      slug: widget.slugHint,
                      size: 64,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _uploading
                ? (isAm ? 'ምስል በመጫን ላይ...' : 'Uploading image...')
                : _displayBasename(
                    widget.imagePath,
                    emptyLabel: isAm ? 'ምስል አልተመረጠም' : 'No image selected',
                  ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: (_uploading || hasImage) ? fgColor : mutedColor,
            ),
          ),
          if (_uploading) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 4,
                color: fgColor,
                backgroundColor: cardBorder,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_upload_image_btn'),
                  label: _uploading
                      ? (isAm ? 'በመጫን ላይ...' : 'Uploading...')
                      : (isAm ? 'ምስል ጫን' : 'Upload Photo'),
                  highContrast: widget.highContrast,
                  onPressed: _uploading ? null : _handleUpload,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_choose_image_btn'),
                  label: isAm ? 'ምስል ምረጥ' : 'Choose Symbol',
                  highContrast: widget.highContrast,
                  onPressed: _uploading
                      ? null
                      : () async {
                          final picked = await showExistingImagePicker(
                            context,
                            registry: widget.registry,
                            currentPath: widget.imagePath,
                            highContrast: widget.highContrast,
                          );
                          if (picked != null) widget.onSelected(picked);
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
    const isAm = kUiLanguage == 'am';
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
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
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
    const isAm = kUiLanguage == 'am';
    final recorder = _recorder ??= AudioRecorder();
    if (_recording) {
      try {
        final stoppedPath = await recorder.stop();
        final recordedPath = (stoppedPath != null && stoppedPath.trim().isNotEmpty)
            ? await media_store.persistWebAudioUrl(stoppedPath)
            : stoppedPath;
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
    const isAm = kUiLanguage == 'am';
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
              widget.defaultCategory == kOwnPageCategory ||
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

      if (mounted) {
        final share = await showShareToLibraryPrompt(
          context,
          language: widget.language,
          highContrast: widget.highContrast,
        );
        if (share == true) {
          try {
            await SharedLibraryService.instance.publishItem(
              labelAm: text,
              labelEn: text,
              imagePath: _imagePath,
              audioAmPath: _audioPath,
              intention: widget.intention?.key,
              categorySlug: widget.intentionCategorySlug,
              // Someone else does not have this folder or category.
              communicatorCategory: widget.defaultCategory == kOwnPageCategory
                  ? 'things'
                  : widget.defaultCategory,
            );
          } catch (_) {
            // Never block local save if library publish fails offline.
          }
        }
      }

      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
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
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_open_library_btn'),
                  label: isAm
                      ? 'ከጋራ ላይብረሪ ምረጥ'
                      : 'Browse Shared Library',
                  highContrast: hc,
                  onPressed: _saving
                      ? null
                      : () async {
                          final added = await showSharedLibraryBrowserDialog(
                            context,
                            repository: widget.repository,
                            language: widget.language,
                            highContrast: hc,
                          );
                          if (added == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Spotlight Long-Press Editor Popup for any Item / Sentence Tile.
///
/// Displays the pressed tile prominently surrounded by controls to edit its
/// tile size, text size, text/sentence, sound/audio, image, and quick actions
/// (favorite, hide/show, delete/reset) with zero [Icon] widgets.
Future<bool?> showTileLongPressEditorDialog(
  BuildContext context, {
  required CommunicationTile tile,
  required Repository repository,
  required TileRepository tileRepository,
  required AssetRegistry registry,
  required AudioService audioService,
  required String language,
  required bool highContrast,
  required int gridColumns,
  required int textSize,
  required Future<void> Function(int cols) onUpdateGridColumns,
  required Future<void> Function(int size) onUpdateTextSize,
  CommunicationIntention? intention,
  String? categorySlug,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _TileLongPressEditorDialog(
      tile: tile,
      repository: repository,
      tileRepository: tileRepository,
      registry: registry,
      audioService: audioService,
      language: language,
      highContrast: highContrast,
      gridColumns: gridColumns,
      textSize: textSize,
      onUpdateGridColumns: onUpdateGridColumns,
      onUpdateTextSize: onUpdateTextSize,
      intention: intention,
      categorySlug: categorySlug,
    ),
  );
}

/// Spotlight Long-Press Editor Popup for any Category Tile.
Future<bool?> showCategoryLongPressEditorDialog(
  BuildContext context, {
  required Category category,
  required String? initialImage,
  required CommunicationIntention intention,
  required Repository repository,
  required AssetRegistry registry,
  required String language,
  required bool highContrast,
  required int gridColumns,
  required int textSize,
  required Future<void> Function(int cols) onUpdateGridColumns,
  required Future<void> Function(int size) onUpdateTextSize,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _CategoryLongPressEditorDialog(
      category: category,
      initialImage: initialImage,
      intention: intention,
      repository: repository,
      registry: registry,
      language: language,
      highContrast: highContrast,
      gridColumns: gridColumns,
      textSize: textSize,
      onUpdateGridColumns: onUpdateGridColumns,
      onUpdateTextSize: onUpdateTextSize,
    ),
  );
}

/// Spotlight Long-Press Editor Popup for any Main Hub Tile.
Future<bool?> showHubLongPressEditorDialog(
  BuildContext context, {
  required CommunicatorCategoryTile hubTile,
  required TileRepository tileRepository,
  required AssetRegistry registry,
  required String language,
  required bool highContrast,
  required int gridColumns,
  required int textSize,
  required Future<void> Function(int cols) onUpdateGridColumns,
  required Future<void> Function(int size) onUpdateTextSize,
  bool isHidden = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _HubLongPressEditorDialog(
      hubTile: hubTile,
      tileRepository: tileRepository,
      registry: registry,
      language: language,
      highContrast: highContrast,
      gridColumns: gridColumns,
      textSize: textSize,
      onUpdateGridColumns: onUpdateGridColumns,
      onUpdateTextSize: onUpdateTextSize,
      isHidden: isHidden,
    ),
  );
}

/// Spotlight Long-Press Editor Popup for any User-Created Hub Folder.
Future<bool?> showFolderLongPressEditorDialog(
  BuildContext context, {
  required CommunicationFolder folder,
  required Repository repository,
  required AssetRegistry registry,
  required String language,
  required bool highContrast,
  required int gridColumns,
  required int textSize,
  required Future<void> Function(int cols) onUpdateGridColumns,
  required Future<void> Function(int size) onUpdateTextSize,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _FolderLongPressEditorDialog(
      folder: folder,
      repository: repository,
      registry: registry,
      language: language,
      highContrast: highContrast,
      gridColumns: gridColumns,
      textSize: textSize,
      onUpdateGridColumns: onUpdateGridColumns,
      onUpdateTextSize: onUpdateTextSize,
    ),
  );
}

class _SpotlightTilePreview extends StatelessWidget {
  const _SpotlightTilePreview({
    required this.imagePath,
    required this.slugHint,
    required this.label,
    required this.textSize,
    required this.gridColumns,
    required this.highContrast,
    this.badgeText,
  });

  final String? imagePath;
  final String slugHint;
  final String label;
  final int textSize;
  final int gridColumns;
  final bool highContrast;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final fontSize = switch (textSize.clamp(0, 2)) {
      0 => 13.0,
      2 => 19.0,
      _ => 16.0,
    };
    final tileWidth = switch (gridColumns) {
      <= 2 => 176.0,
      4 => 126.0,
      _ => 148.0,
    };
    final symbolSize = switch (gridColumns) {
      <= 2 => 68.0,
      4 => 48.0,
      _ => 58.0,
    };
    final bgColor = highContrast ? const Color(0xFF0F172A) : Colors.white;
    final borderColor =
        highContrast ? Colors.white70 : const Color(0xFFCBD5E1);
    final fgColor = highContrast ? Colors.white : const Color(0xFF0F172A);
    final pillBg =
        highContrast ? const Color(0xFF1E293B) : const Color(0xFFEFF4FA);

    return Center(
      child: AnimatedContainer(
        key: const Key('tile_spotlight_preview'),
        duration: const Duration(milliseconds: 160),
        width: tileWidth,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor, width: 1.6),
          boxShadow: highContrast
              ? null
              : const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x160F172A),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeText != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeText!,
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
            AacSymbol(path: imagePath, slug: slugHint, size: symbolSize),
            const SizedBox(height: 8),
            Text(
              label.isEmpty ? '...' : label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddSizeSection extends StatelessWidget {
  const _QuickAddSizeSection({
    required this.gridColumns,
    required this.textSize,
    required this.language,
    required this.highContrast,
    required this.onGridColumnsChanged,
    required this.onTextSizeChanged,
  });

  final int gridColumns;
  final int textSize;
  final String language;
  final bool highContrast;
  final ValueChanged<int> onGridColumnsChanged;
  final ValueChanged<int> onTextSizeChanged;

  Widget _buildOptionChip({
    required Key buttonKey,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final selectedBg = highContrast ? Colors.white : const Color(0xFF111827);
    final selectedFg = highContrast ? Colors.black : Colors.white;
    final idleBg = highContrast ? const Color(0xFF111827) : Colors.white;
    final idleFg = highContrast ? Colors.white : const Color(0xFF1E293B);
    final border = selected
        ? selectedBg
        : (highContrast ? Colors.white54 : const Color(0xFFCBD5E1));

    return Expanded(
      child: OutlinedButton(
        key: buttonKey,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          backgroundColor: selected ? selectedBg : idleBg,
          foregroundColor: selected ? selectedFg : idleFg,
          side: BorderSide(color: border, width: selected ? 1.8 : 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Menbere',
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const isAm = kUiLanguage == 'am';
    final cardBg =
        highContrast ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC);
    final cardBorder = highContrast ? Colors.white38 : const Color(0xFFE2E8F0);
    final labelColor = highContrast ? Colors.white70 : const Color(0xFF475569);
    final activeCols = gridColumns <= 2 ? 2 : (gridColumns >= 4 ? 4 : 3);
    final activeText = textSize.clamp(0, 2);

    return Container(
      key: const Key('tile_edit_size_section'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAm ? 'የካርድ መጠን' : 'Tile Size',
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildOptionChip(
                buttonKey: const Key('tile_size_large_btn'),
                label: isAm ? 'ትልቅ' : 'Large',
                selected: activeCols == 2,
                onTap: () => onGridColumnsChanged(2),
              ),
              const SizedBox(width: 6),
              _buildOptionChip(
                buttonKey: const Key('tile_size_medium_btn'),
                label: isAm ? 'መካከለኛ' : 'Medium',
                selected: activeCols == 3,
                onTap: () => onGridColumnsChanged(3),
              ),
              const SizedBox(width: 6),
              _buildOptionChip(
                buttonKey: const Key('tile_size_compact_btn'),
                label: isAm ? 'ትንሽ' : 'Compact',
                selected: activeCols == 4,
                onTap: () => onGridColumnsChanged(4),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isAm ? 'የጽሑፍ መጠን' : 'Text Size',
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildOptionChip(
                buttonKey: const Key('text_size_small_btn'),
                label: isAm ? 'ትንሽ' : 'Small',
                selected: activeText == 0,
                onTap: () => onTextSizeChanged(0),
              ),
              const SizedBox(width: 6),
              _buildOptionChip(
                buttonKey: const Key('text_size_medium_btn'),
                label: isAm ? 'መካከለኛ' : 'Medium',
                selected: activeText == 1,
                onTap: () => onTextSizeChanged(1),
              ),
              const SizedBox(width: 6),
              _buildOptionChip(
                buttonKey: const Key('text_size_large_btn'),
                label: isAm ? 'ትልቅ' : 'Large',
                selected: activeText == 2,
                onTap: () => onTextSizeChanged(2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileLongPressEditorDialog extends StatefulWidget {
  const _TileLongPressEditorDialog({
    required this.tile,
    required this.repository,
    required this.tileRepository,
    required this.registry,
    required this.audioService,
    required this.language,
    required this.highContrast,
    required this.gridColumns,
    required this.textSize,
    required this.onUpdateGridColumns,
    required this.onUpdateTextSize,
    this.intention,
    this.categorySlug,
  });

  final CommunicationTile tile;
  final Repository repository;
  final TileRepository tileRepository;
  final AssetRegistry registry;
  final AudioService audioService;
  final String language;
  final bool highContrast;
  final int gridColumns;
  final int textSize;
  final Future<void> Function(int cols) onUpdateGridColumns;
  final Future<void> Function(int size) onUpdateTextSize;
  final CommunicationIntention? intention;
  final String? categorySlug;

  @override
  State<_TileLongPressEditorDialog> createState() =>
      _TileLongPressEditorDialogState();
}

class _TileLongPressEditorDialogState
    extends State<_TileLongPressEditorDialog> {
  late final TextEditingController _textCtrl;
  AudioRecorder? _recorder;
  late String _initialText;
  late String? _initialAudioPath;
  late String? _imagePath;
  late String? _audioPath;
  late int _gridColumns;
  late int _textSize;
  late bool _isFavorite;
  late bool _isHidden;
  ContextExpression? _existingCtx;
  bool _recording = false;
  bool _saving = false;
  bool _mutated = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tile = widget.tile;
    _initialText = tile.sentenceOverrideFor(widget.language) ??
        tile.displayLabel(widget.language);
    _textCtrl = TextEditingController(text: _initialText);
    _imagePath = tile.imagePath;
    _initialAudioPath = tile.audioFor(widget.language);
    _audioPath = _initialAudioPath;
    _gridColumns = widget.gridColumns;
    _textSize = widget.textSize;
    _isFavorite = tile.isFavorite;
    _isHidden = tile.isHidden;
    _textCtrl.addListener(_onTextChanged);
    _loadContextExpression();
  }

  bool get _needsMatchingAudio {
    final text = _textCtrl.text.trim();
    final textChanged = text.isNotEmpty && text != _initialText;
    final audioUpdated = _audioPath != null &&
        _audioPath!.trim().isNotEmpty &&
        _audioPath != _initialAudioPath;
    return textChanged && !audioUpdated;
  }

  void _onTextChanged() {
    if (!mounted) return;
    setState(() {
      if (_error != null && !_needsMatchingAudio) {
        _error = null;
      }
    });
  }

  Future<void> _loadContextExpression() async {
    final intention = widget.intention;
    if (intention == null) return;
    try {
      final ctxExpr = await widget.tileRepository.getContextExpressionFor(
        widget.tile.tileKey,
        intention,
      );
      if (!mounted || ctxExpr == null) return;
      _existingCtx = ctxExpr;
      final ctxText = ctxExpr.textFor(widget.language);
      final ctxAudio = ctxExpr.audioFor(widget.language);
      setState(() {
        if (ctxText != null &&
            ctxText.trim().isNotEmpty &&
            _textCtrl.text == _initialText) {
          _initialText = ctxText.trim();
          _textCtrl.text = _initialText;
        }
        if (ctxAudio != null && ctxAudio.trim().isNotEmpty) {
          _initialAudioPath = ctxAudio.trim();
          _audioPath = _initialAudioPath;
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _recorder?.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    const isAm = kUiLanguage == 'am';
    final recorder = _recorder ??= AudioRecorder();
    if (_recording) {
      try {
        final stoppedPath = await recorder.stop();
        final recordedPath = (stoppedPath != null && stoppedPath.trim().isNotEmpty)
            ? await media_store.persistWebAudioUrl(stoppedPath)
            : stoppedPath;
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

  Future<void> _toggleFavorite() async {
    final nowFav = await widget.tileRepository.toggleFavorite(
      widget.tile.tileKey,
      defaultIntention: widget.intention,
    );
    if (!mounted) return;
    setState(() {
      _isFavorite = nowFav;
      _mutated = true;
    });
  }

  Future<void> _toggleHidden() async {
    final nextHidden = !_isHidden;
    await widget.tileRepository.setTileHidden(
      widget.tile.tileKey,
      nextHidden,
      categorySlug: widget.categorySlug,
    );
    if (!mounted) return;
    setState(() {
      _isHidden = nextHidden;
      _mutated = true;
    });
  }

  Future<void> _deleteOrReset() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.tile.isCustom && widget.tile.customId != null) {
        await widget.tileRepository.deleteCustomWord(widget.tile.customId!);
      } else if (widget.tile.hasOverride) {
        await widget.tileRepository.resetTileOverride(widget.tile.tileKey);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    const isAm = kUiLanguage == 'am';
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = isAm
            ? 'እባክዎ ቃል ወይም ዓረፍተ ነገር ያስገቡ።'
            : 'Please enter a sentence or word.',
      );
      return;
    }
    if (_needsMatchingAudio) {
      setState(
        () => _error = isAm
            ? 'ዓረፍተ ነገሩን ስለቀየሩ የሚመሳሰል ድምፅ መቅዳት፣ መጫን ወይም መምረጥ አለብዎት።'
            : 'You edited the sentence. Please record, upload, or choose matching audio before saving.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_gridColumns != widget.gridColumns) {
        await widget.onUpdateGridColumns(_gridColumns);
      }
      if (_textSize != widget.textSize) {
        await widget.onUpdateTextSize(_textSize);
      }

      final tile = widget.tile;
      final lang = widget.language;
      final textChanged = text != _initialText;
      final audioChanged = _audioPath != _initialAudioPath;
      final imageChanged = _imagePath != tile.imagePath;

      if (tile.isCustom || textChanged || audioChanged || imageChanged) {
        final input = CustomWordInput(
          labelEn: (lang == 'en' && textChanged) ? text : tile.labelEn,
          labelAm: (lang == 'am' && textChanged) ? text : tile.labelAm,
          labelOm: (lang == 'om' && textChanged) ? text : tile.labelOm,
          labelTi: (lang == 'ti' && textChanged) ? text : tile.labelTi,
          imagePath: _imagePath,
          audioEn: lang == 'en' ? _audioPath : tile.audioFor('en'),
          audioAm: lang == 'am' ? _audioPath : tile.audioFor('am'),
          audioOm: lang == 'om' ? _audioPath : tile.audioFor('om'),
          audioTi: lang == 'ti' ? _audioPath : tile.audioFor('ti'),
          communicatorCategory: tile.communicatorCategory,
          templateType: tile.templateType,
          articleEn: tile.articleFor('en'),
          articleAm: tile.articleFor('am'),
          articleOm: tile.articleFor('om'),
          articleTi: tile.articleFor('ti'),
          isPluralEn: tile.isPluralFor('en'),
          isPluralAm: tile.isPluralFor('am'),
          isPluralOm: tile.isPluralFor('om'),
          isPluralTi: tile.isPluralFor('ti'),
          sentenceOverrideEn: (lang == 'en' && textChanged)
              ? text
              : tile.sentenceOverrideFor('en'),
          sentenceOverrideAm: (lang == 'am' && textChanged)
              ? text
              : tile.sentenceOverrideFor('am'),
          sentenceOverrideOm: (lang == 'om' && textChanged)
              ? text
              : tile.sentenceOverrideFor('om'),
          sentenceOverrideTi: (lang == 'ti' && textChanged)
              ? text
              : tile.sentenceOverrideFor('ti'),
          isHidden: _isHidden,
        );

        if (tile.isCustom && tile.customId != null) {
          await widget.repository.saveCustomWord(
            input,
            existingId: tile.customId,
          );
        } else {
          await widget.tileRepository.saveTileOverride(tile.tileKey, input);
        }
      }

      final intention = widget.intention;
      if (intention != null && (textChanged || audioChanged)) {
        final base = _existingCtx;
        await widget.repository.saveContextExpression(
          ContextExpression(
            tileKey: tile.tileKey,
            intention: intention.key,
            textAm: lang == 'am' ? text : (base?.textAm ?? tile.labelAm),
            textEn: lang == 'en' ? text : (base?.textEn ?? tile.labelEn),
            textOm: lang == 'om' ? text : (base?.textOm ?? tile.labelOm),
            textTi: lang == 'ti' ? text : (base?.textTi ?? tile.labelTi),
            audioAm:
                lang == 'am' ? _audioPath : (base?.audioAm ?? tile.audioFor('am')),
            audioEn:
                lang == 'en' ? _audioPath : (base?.audioEn ?? tile.audioFor('en')),
            audioOm:
                lang == 'om' ? _audioPath : (base?.audioOm ?? tile.audioFor('om')),
            audioTi:
                lang == 'ti' ? _audioPath : (base?.audioTi ?? tile.audioFor('ti')),
            isCustomOverride: true,
          ),
        );
      }

      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
    final hc = widget.highContrast;
    final tile = widget.tile;
    final needsAudio = _needsMatchingAudio;
    final audioCardBg =
        hc ? const Color(0xFF1F2937) : const Color(0xFFF8FAFC);
    final audioCardBorder = needsAudio && !_recording
        ? const Color(0xFFEF4444)
        : (hc ? Colors.white38 : const Color(0xFFE2E8F0));
    final labelColor = hc ? Colors.white70 : const Color(0xFF475569);
    final hasAudio = _audioPath != null && _audioPath!.trim().isNotEmpty;
    final badgeBg = (_recording || needsAudio)
        ? const Color(0xFFFEE2E2)
        : (hasAudio
            ? const Color(0xFFD1FAE5)
            : (hc ? const Color(0xFF334155) : const Color(0xFFE2E8F0)));
    final badgeFg = (_recording || needsAudio)
        ? const Color(0xFFB91C1C)
        : (hasAudio
            ? const Color(0xFF065F46)
            : (hc ? Colors.white70 : const Color(0xFF475569)));
    final badgeText = _recording
        ? (isAm ? 'በመቅዳት ላይ...' : 'Recording...')
        : (needsAudio
            ? (isAm ? 'ድምፅ ያስፈልጋል' : 'Audio required')
            : _displayBasename(
                _audioPath,
                emptyLabel: isAm ? 'TTS ድምፅ' : 'Uses TTS',
              ));

    return _QuickAddShell(
      dialogKey: const Key('tile_long_press_editor_dialog'),
      title: isAm ? 'ካርድ አስተካክል' : 'Edit Tile',
      subtitle: isAm
          ? 'መጠን፣ ጽሑፍ፣ ድምፅ እና ምስል ያስተካክሉ'
          : 'Adjust size, text, sound & picture',
      highContrast: hc,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(_mutated),
      onSave: _save,
      children: [
        _SpotlightTilePreview(
          imagePath: _imagePath,
          slugHint: tile.slug,
          label: _textCtrl.text.trim(),
          textSize: _textSize,
          gridColumns: _gridColumns,
          highContrast: hc,
          badgeText: widget.intention == null
              ? null
              : _intentionBadgeLabel(widget.intention!, kUiLanguage),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickAddSegmentButton(
                buttonKey: const Key('tile_edit_fav_btn'),
                label: _isFavorite
                    ? (isAm ? '★ ተወዳጅ' : '★ Starred')
                    : (isAm ? '☆ ተወዳጅ' : '☆ Favorite'),
                highContrast: hc,
                onPressed: _saving ? null : _toggleFavorite,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _QuickAddSegmentButton(
                buttonKey: const Key('tile_edit_hide_btn'),
                label: _isHidden
                    ? (isAm ? 'አሳይ' : 'Show')
                    : (isAm ? 'ደብቅ' : 'Hide'),
                highContrast: hc,
                onPressed: _saving ? null : _toggleHidden,
              ),
            ),
            if (tile.isCustom && tile.customId != null) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('tile_edit_delete_btn'),
                  label: isAm ? 'አጥፋ' : 'Delete',
                  activeDanger: true,
                  highContrast: hc,
                  onPressed: _saving ? null : _deleteOrReset,
                ),
              ),
            ] else if (tile.hasOverride) ...[
              const SizedBox(width: 6),
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('tile_edit_reset_btn'),
                  label: isAm ? 'መልስ' : 'Reset',
                  highContrast: hc,
                  onPressed: _saving ? null : _deleteOrReset,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        _QuickAddSizeSection(
          gridColumns: _gridColumns,
          textSize: _textSize,
          language: widget.language,
          highContrast: hc,
          onGridColumnsChanged: (cols) => setState(() => _gridColumns = cols),
          onTextSizeChanged: (sz) => setState(() => _textSize = sz),
        ),
        const SizedBox(height: 14),
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: tile.slug,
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
          hint: isAm ? 'እዚህ ይጻፉ...' : 'Type here...',
          highContrast: hc,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: audioCardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: audioCardBorder,
              width: needsAudio && !_recording ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    isAm ? 'ድምፅ' : 'Sound',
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
                      key: needsAudio && !_recording
                          ? const Key('tile_edit_audio_required_badge')
                          : null,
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
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('quick_add_open_library_btn'),
                  label: isAm
                      ? 'ከጋራ ላይብረሪ ምረጥ'
                      : 'Browse Shared Library',
                  highContrast: hc,
                  onPressed: _saving
                      ? null
                      : () async {
                          final added = await showSharedLibraryBrowserDialog(
                            context,
                            repository: widget.repository,
                            language: widget.language,
                            highContrast: hc,
                          );
                          if (added == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryLongPressEditorDialog extends StatefulWidget {
  const _CategoryLongPressEditorDialog({
    required this.category,
    required this.initialImage,
    required this.intention,
    required this.repository,
    required this.registry,
    required this.language,
    required this.highContrast,
    required this.gridColumns,
    required this.textSize,
    required this.onUpdateGridColumns,
    required this.onUpdateTextSize,
  });

  final Category category;
  final String? initialImage;
  final CommunicationIntention intention;
  final Repository repository;
  final AssetRegistry registry;
  final String language;
  final bool highContrast;
  final int gridColumns;
  final int textSize;
  final Future<void> Function(int cols) onUpdateGridColumns;
  final Future<void> Function(int size) onUpdateTextSize;

  @override
  State<_CategoryLongPressEditorDialog> createState() =>
      _CategoryLongPressEditorDialogState();
}

class _CategoryLongPressEditorDialogState
    extends State<_CategoryLongPressEditorDialog> {
  late final TextEditingController _nameCtrl;
  String? _imagePath;
  late int _gridColumns;
  late int _textSize;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.category.primaryName(widget.language),
    )..addListener(_onTextChanged);
    _imagePath = widget.initialImage;
    _gridColumns = widget.gridColumns;
    _textSize = widget.textSize;
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onTextChanged);
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    const isAm = kUiLanguage == 'am';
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
      if (_gridColumns != widget.gridColumns) {
        await widget.onUpdateGridColumns(_gridColumns);
      }
      if (_textSize != widget.textSize) {
        await widget.onUpdateTextSize(_textSize);
      }

      final cat = widget.category;
      final lang = widget.language;
      await widget.repository.saveCategory(
        Category(
          id: cat.id,
          slug: cat.slug,
          nameAm: (lang != 'en' && lang != 'om' && lang != 'ti')
              ? text
              : cat.nameAm,
          nameEn: lang == 'en' ? text : cat.nameEn,
          nameOm: lang == 'om' ? text : cat.nameOm,
          nameTi: lang == 'ti' ? text : cat.nameTi,
          icon: _imagePath,
          color: cat.color,
          sortOrder: cat.sortOrder,
        ),
        intention: widget.intention.key,
      );

      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
    final hc = widget.highContrast;
    return _QuickAddShell(
      dialogKey: const Key('category_long_press_editor_dialog'),
      title: isAm ? 'ምድብ አስተካክል' : 'Edit Category',
      subtitle: isAm
          ? 'መጠን፣ ስም እና ምስል ያስተካክሉ'
          : 'Adjust size, name & picture',
      highContrast: hc,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(false),
      onSave: _save,
      children: [
        _SpotlightTilePreview(
          imagePath: _imagePath,
          slugHint: widget.category.slug,
          label: _nameCtrl.text.trim(),
          textSize: _textSize,
          gridColumns: _gridColumns,
          highContrast: hc,
          badgeText: _intentionBadgeLabel(widget.intention, kUiLanguage),
        ),
        const SizedBox(height: 14),
        _QuickAddSizeSection(
          gridColumns: _gridColumns,
          textSize: _textSize,
          language: widget.language,
          highContrast: hc,
          onGridColumnsChanged: (cols) => setState(() => _gridColumns = cols),
          onTextSizeChanged: (sz) => setState(() => _textSize = sz),
        ),
        const SizedBox(height: 14),
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: widget.category.slug,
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
          controller: _nameCtrl,
          label: isAm ? 'የምድብ ስም' : 'Category Name',
          hint: isAm ? 'እዚህ ይጻፉ...' : 'Type here...',
          highContrast: hc,
        ),
      ],
    );
  }
}

class _HubLongPressEditorDialog extends StatefulWidget {
  const _HubLongPressEditorDialog({
    required this.hubTile,
    required this.tileRepository,
    required this.registry,
    required this.language,
    required this.highContrast,
    required this.gridColumns,
    required this.textSize,
    required this.onUpdateGridColumns,
    required this.onUpdateTextSize,
    this.isHidden = false,
  });

  final CommunicatorCategoryTile hubTile;
  final TileRepository tileRepository;
  final AssetRegistry registry;
  final String language;
  final bool highContrast;
  final int gridColumns;
  final int textSize;
  final Future<void> Function(int cols) onUpdateGridColumns;
  final Future<void> Function(int size) onUpdateTextSize;
  final bool isHidden;

  @override
  State<_HubLongPressEditorDialog> createState() =>
      _HubLongPressEditorDialogState();
}

class _HubLongPressEditorDialogState extends State<_HubLongPressEditorDialog> {
  late final TextEditingController _nameCtrl;
  String? _imagePath;
  late int _gridColumns;
  late int _textSize;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.hubTile.primaryName(widget.language),
    )..addListener(_onTextChanged);
    _imagePath = widget.hubTile.imagePath;
    _gridColumns = widget.gridColumns;
    _textSize = widget.textSize;
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onTextChanged);
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleDeleteHub() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.tileRepository.setTileHidden(
        'home_cat:${widget.hubTile.slug}',
        !widget.isHidden,
        categorySlug: 'home',
      );
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  Future<void> _resetToDefault() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.tileRepository
          .resetTileOverride('home_cat:${widget.hubTile.slug}');
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    const isAm = kUiLanguage == 'am';
    final text = _nameCtrl.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = isAm ? 'እባክዎ ስም ያስገቡ።' : 'Please enter a title.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_gridColumns != widget.gridColumns) {
        await widget.onUpdateGridColumns(_gridColumns);
      }
      if (_textSize != widget.textSize) {
        await widget.onUpdateTextSize(_textSize);
      }

      final hub = widget.hubTile;
      final lang = widget.language;
      await widget.tileRepository.saveTileOverride(
        'home_cat:${hub.slug}',
        CustomWordInput(
          labelEn: lang == 'en' ? text : hub.en,
          labelAm: (lang != 'en' && lang != 'om' && lang != 'ti')
              ? text
              : hub.am,
          labelOm: lang == 'om' ? text : hub.om,
          labelTi: lang == 'ti' ? text : hub.ti,
          imagePath: _imagePath,
          communicatorCategory: 'home',
          templateType: 'category',
        ),
      );

      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
    final hc = widget.highContrast;
    return _QuickAddShell(
      dialogKey: const Key('hub_long_press_editor_dialog'),
      title: isAm ? 'ዋና ካርድ አስተካክል' : 'Edit Hub Tile',
      subtitle: isAm
          ? 'መጠን፣ ስም እና ምስል ያስተካክሉ'
          : 'Adjust size, title & picture',
      highContrast: hc,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(false),
      onSave: _save,
      children: [
        _SpotlightTilePreview(
          imagePath: _imagePath,
          slugHint: widget.hubTile.slug,
          label: _nameCtrl.text.trim(),
          textSize: _textSize,
          gridColumns: _gridColumns,
          highContrast: hc,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickAddSegmentButton(
                buttonKey: const Key('hub_edit_delete_btn'),
                label: widget.isHidden
                    ? (isAm ? 'መልስ' : 'Restore')
                    : (isAm ? 'አጥፋ' : 'Delete'),
                activeDanger: !widget.isHidden,
                highContrast: hc,
                onPressed: _saving ? null : _toggleDeleteHub,
              ),
            ),
            if (widget.hubTile.hasOverride) ...[
              const SizedBox(width: 8),
              Expanded(
                child: _QuickAddSegmentButton(
                  buttonKey: const Key('hub_edit_reset_btn'),
                  label: isAm ? 'መልስ' : 'Reset',
                  highContrast: hc,
                  onPressed: _saving ? null : _resetToDefault,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        _QuickAddSizeSection(
          gridColumns: _gridColumns,
          textSize: _textSize,
          language: widget.language,
          highContrast: hc,
          onGridColumnsChanged: (cols) => setState(() => _gridColumns = cols),
          onTextSizeChanged: (sz) => setState(() => _textSize = sz),
        ),
        const SizedBox(height: 14),
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: widget.hubTile.slug,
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
          controller: _nameCtrl,
          label: isAm ? 'የዋና ካርድ ስም' : 'Hub Title',
          hint: isAm ? 'እዚህ ይጻፉ...' : 'Type here...',
          highContrast: hc,
        ),
      ],
    );
  }
}

class _FolderLongPressEditorDialog extends StatefulWidget {
  const _FolderLongPressEditorDialog({
    required this.folder,
    required this.repository,
    required this.registry,
    required this.language,
    required this.highContrast,
    required this.gridColumns,
    required this.textSize,
    required this.onUpdateGridColumns,
    required this.onUpdateTextSize,
  });

  final CommunicationFolder folder;
  final Repository repository;
  final AssetRegistry registry;
  final String language;
  final bool highContrast;
  final int gridColumns;
  final int textSize;
  final Future<void> Function(int cols) onUpdateGridColumns;
  final Future<void> Function(int size) onUpdateTextSize;

  @override
  State<_FolderLongPressEditorDialog> createState() =>
      _FolderLongPressEditorDialogState();
}

class _FolderLongPressEditorDialogState
    extends State<_FolderLongPressEditorDialog> {
  late final TextEditingController _nameCtrl;
  String? _imagePath;
  late int _gridColumns;
  late int _textSize;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.folder.primaryName(widget.language),
    )..addListener(_onTextChanged);
    _imagePath = widget.folder.iconPath ?? 'symbols/all_core.png';
    _gridColumns = widget.gridColumns;
    _textSize = widget.textSize;
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onTextChanged);
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteFolder() async {
    final folderId = widget.folder.id;
    if (folderId == null) {
      if (mounted) Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.deleteFolder(folderId);
      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    const isAm = kUiLanguage == 'am';
    final text = _nameCtrl.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = isAm ? 'እባክዎ ስም ያስገቡ።' : 'Please enter a title.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_gridColumns != widget.gridColumns) {
        await widget.onUpdateGridColumns(_gridColumns);
      }
      if (_textSize != widget.textSize) {
        await widget.onUpdateTextSize(_textSize);
      }

      final f = widget.folder;
      final lang = widget.language;
      await widget.repository.saveFolder(
        f.copyWith(
          nameEn: lang == 'en' ? text : f.nameEn,
          nameAm: (lang != 'en' && lang != 'om' && lang != 'ti')
              ? text
              : f.nameAm,
          nameOm: lang == 'om' ? text : f.nameOm,
          nameTi: lang == 'ti' ? text : f.nameTi,
          iconPath: _imagePath,
        ),
      );

      if (mounted) Navigator.of(context).pop(true);
    } on FreeTierLimitException catch (e) {
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop(false);
      await nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProSubscriptionPage(requestedFeature: 'Unlimited ${e.what}s'),
        ),
      );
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
    const isAm = kUiLanguage == 'am';
    final hc = widget.highContrast;
    return _QuickAddShell(
      dialogKey: const Key('folder_long_press_editor_dialog'),
      title: isAm ? 'ማህደር አስተካክል' : 'Edit Hub Folder',
      subtitle: isAm
          ? 'መጠን፣ ስም እና ምስል ያስተካክሉ'
          : 'Adjust size, title & picture',
      highContrast: hc,
      language: widget.language,
      saving: _saving,
      error: _error,
      onCancel: () => Navigator.of(context).pop(false),
      onSave: _save,
      children: [
        _SpotlightTilePreview(
          imagePath: _imagePath,
          slugHint: 'folder_${widget.folder.id ?? 0}',
          label: _nameCtrl.text.trim(),
          textSize: _textSize,
          gridColumns: _gridColumns,
          highContrast: hc,
        ),
        const SizedBox(height: 12),
        _QuickAddSegmentButton(
          buttonKey: const Key('hub_edit_delete_btn'),
          label: isAm ? 'አጥፋ' : 'Delete',
          activeDanger: true,
          highContrast: hc,
          onPressed: _saving ? null : _deleteFolder,
        ),
        const SizedBox(height: 14),
        _QuickAddSizeSection(
          gridColumns: _gridColumns,
          textSize: _textSize,
          language: widget.language,
          highContrast: hc,
          onGridColumnsChanged: (cols) => setState(() => _gridColumns = cols),
          onTextSizeChanged: (sz) => setState(() => _textSize = sz),
        ),
        const SizedBox(height: 14),
        _QuickAddImageSection(
          imagePath: _imagePath,
          slugHint: 'folder_${widget.folder.id ?? 0}',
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
          controller: _nameCtrl,
          label: isAm ? 'የማህደር ስም' : 'Folder Name',
          hint: isAm ? 'እዚህ ይጻፉ...' : 'Type here...',
          highContrast: hc,
        ),
      ],
    );
  }
}
