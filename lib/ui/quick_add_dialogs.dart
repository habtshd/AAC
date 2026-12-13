import 'dart:io';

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
  return media_store.saveImage(File(picked.path));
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

class _QuickAddImagePickerRow extends StatelessWidget {
  const _QuickAddImagePickerRow({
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
    return Row(
      children: [
        AacSymbol(path: imagePath, slug: slugHint, size: 44),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _displayBasename(
              imagePath,
              emptyLabel: isAm ? 'ምስል አልተመረጠም' : 'No image',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'Menbere', fontSize: 12.5),
          ),
        ),
        OutlinedButton(
          key: const Key('quick_add_choose_image_btn'),
          onPressed: () async {
            final picked = await showExistingImagePicker(
              context,
              registry: registry,
              currentPath: imagePath,
              highContrast: highContrast,
            );
            if (picked != null) onSelected(picked);
          },
          child: Text(isAm ? 'ምረጥ' : 'Choose'),
        ),
        const SizedBox(width: 6),
        OutlinedButton(
          key: const Key('quick_add_upload_image_btn'),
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
          child: Text(isAm ? 'ጫን' : 'Upload'),
        ),
      ],
    );
  }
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
      title: language == 'am' ? '+ ማህደር ጨምር' : '+ Add Hub / Folder',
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
      title: language == 'am' ? '+ ምድብ ጨምር' : '+ Add Category',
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

class _QuickAddNameAndImageDialog extends StatefulWidget {
  const _QuickAddNameAndImageDialog({
    required this.dialogKey,
    required this.title,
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

  @override
  Widget build(BuildContext context) {
    final isAm = widget.language == 'am';
    return AlertDialog(
      key: widget.dialogKey,
      title: Text(
        widget.title,
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('quick_add_text_field'),
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.fieldLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            _QuickAddImagePickerRow(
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
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Menbere',
                  color: Colors.red,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('quick_add_cancel_btn'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(isAm ? 'ተው' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('quick_add_save_btn'),
          onPressed: _saving
              ? null
              : () async {
                  final text = _nameCtrl.text.trim();
                  if (text.isEmpty) {
                    setState(
                      () => _error =
                          isAm ? 'እባክዎ ስም ያስገቡ።' : 'Please enter a name.',
                    );
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    await widget.onSave(text, _imagePath);
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (e) {
                    if (!mounted) return;
                    setState(() {
                      _saving = false;
                      _error = '$e';
                    });
                  }
                },
          child: Text(isAm ? 'አስቀምጥ' : 'Save'),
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
        final encoder =
            supportsAac ? AudioEncoder.aacLc : AudioEncoder.wav;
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
        () => _error =
            isAm ? 'እባክዎ ቃል ወይም ዓረፍተ ነገር ያስገቡ።' : 'Please enter a sentence or word.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final templateType =
          (widget.defaultCategory == 'responses' ||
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
    return AlertDialog(
      key: const Key('quick_add_sentence_dialog'),
      title: Text(
        isAm ? '+ ቃል / ዓረፍተ ነገር ጨምር' : '+ Add Sentence / Tile',
        style: const TextStyle(fontFamily: 'Menbere', fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('quick_add_text_field'),
              controller: _textCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: isAm ? 'ቃል ወይም ዓረፍተ ነገር' : 'Word or Sentence',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            _QuickAddImagePickerRow(
              imagePath: _imagePath,
              slugHint: 'custom_sentence',
              highContrast: widget.highContrast,
              registry: widget.registry,
              language: widget.language,
              onSelected: (path) => setState(() {
                _imagePath = path;
                _error = null;
              }),
              onError: (msg) => setState(() => _error = msg),
            ),
            const SizedBox(height: 12),
            Text(
              _displayBasename(
                _audioPath,
                emptyLabel: isAm ? 'ድምፅ አልተመረጠም (TTS ይጠቀማል)' : 'No audio selected (uses TTS)',
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'Menbere', fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: const Key('quick_add_record_audio_btn'),
                  onPressed: _saving ? null : _toggleRecording,
                  child: Text(
                    _recording
                        ? (isAm ? 'አቁም' : 'Stop')
                        : (isAm ? 'ቅዳ' : 'Record'),
                  ),
                ),
                OutlinedButton(
                  key: const Key('quick_add_upload_audio_btn'),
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
                  child: Text(isAm ? 'ድምፅ ጫን' : 'Upload'),
                ),
                OutlinedButton(
                  key: const Key('quick_add_library_audio_btn'),
                  onPressed: _saving
                      ? null
                      : () async {
                          final picked = await showExistingAudioPicker(
                            context,
                            registry: widget.registry,
                            audioService: widget.audioService,
                            language: widget.language,
                            currentPath: _audioPath,
                            highContrast: widget.highContrast,
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _audioPath = picked;
                              _error = null;
                            });
                          }
                        },
                  child: Text(isAm ? 'ካለው ምረጥ' : 'Library'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Menbere',
                  color: Colors.red,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('quick_add_cancel_btn'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(isAm ? 'ተው' : 'Cancel'),
        ),
        FilledButton(
          key: const Key('quick_add_save_btn'),
          onPressed: _saving ? null : _save,
          child: Text(isAm ? 'አስቀምጥ' : 'Save'),
        ),
      ],
    );
  }
}
