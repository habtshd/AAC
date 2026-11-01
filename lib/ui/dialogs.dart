import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../data/models.dart';
import '../providers.dart';
import '../services/media_store.dart';

void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Consumer(builder: (context, ref, _) {
      final s = ref.watch(settingsProvider);
      final notifier = ref.read(settingsProvider.notifier);
      final currentPin = ref.watch(editPinProvider);
      final repo = ref.read(repositoryProvider);

      final screenWidth = MediaQuery.of(context).size.width;
      final gridWidth = screenWidth >= 600 ? screenWidth - 168 : screenWidth;
      final maxCols = ((gridWidth - 12) ~/ 100).clamp(2, 6);

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('High contrast mode',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Black background with colored borders'),
                  value: s.highContrast,
                  onChanged: (v) => notifier.setHighContrast(v),
                ),
                const SizedBox(height: 8),
                const Text('Text size',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(value: 0, label: Text('Normal')),
                    ButtonSegment<int>(value: 1, label: Text('Large')),
                    ButtonSegment<int>(value: 2, label: Text('Extra Large')),
                  ],
                  selected: {s.textSize},
                  onSelectionChanged: (set) {
                    if (set.isNotEmpty) notifier.setTextSize(set.first);
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Grid columns: ${s.gridColumns}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    if (s.gridColumns > maxCols)
                      Text('Reduced to $maxCols for 88 dp targets',
                          style: const TextStyle(
                              color: Colors.orange, fontSize: 12)),
                  ],
                ),
                Slider(
                  min: 2,
                  max: 6,
                  divisions: 4,
                  value: s.gridColumns.toDouble(),
                  label: '${s.gridColumns}',
                  onChanged: (v) => notifier.setGridColumns(v.round()),
                ),
                const SizedBox(height: 8),
                Text(
                  s.touchDelayMs == 0
                      ? 'Touch delay: off (tap to select)'
                      : 'Touch delay: hold ${s.touchDelayMs} ms',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Slider(
                  min: 0,
                  max: 1500,
                  divisions: 15,
                  value: s.touchDelayMs.toDouble(),
                  label: '${s.touchDelayMs} ms',
                  onChanged: (v) => notifier.setTouchDelay(v.round()),
                ),
                const SizedBox(height: 8),
                Text('Clip gap: ${s.clipGapMs} ms',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Slider(
                  min: 0,
                  max: 500,
                  divisions: 10,
                  value: s.clipGapMs.toDouble().clamp(0, 500),
                  label: '${s.clipGapMs} ms',
                  onChanged: (v) => notifier.setClipGap(v.round()),
                ),
                const Divider(height: 24),
                const Text('Caregiver PIN',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (currentPin == null || currentPin.isEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.pin),
                    label: const Text('Set Caregiver PIN'),
                    onPressed: () async {
                      final pin = await showPinDialog(
                        context,
                        title: 'Set 4-digit PIN',
                        hint: 'Enter 4 digits',
                      );
                      if (pin != null && pin.length == 4) {
                        // Stored in the settings table under the name edit_pin as plain text.
                        // This is a casual lock to stop accidental edits, not security.
                        await repo.saveSetting('edit_pin', pin);
                        ref.read(editPinProvider.notifier).state = pin;
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('PIN set successfully')),
                          );
                        }
                      }
                    },
                  )
                else
                  Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.password),
                        label: const Text('Change PIN'),
                        onPressed: () async {
                          final oldPin = await showPinDialog(
                            context,
                            title: 'Enter current PIN',
                          );
                          if (oldPin != currentPin) {
                            if (context.mounted && oldPin != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Incorrect current PIN')),
                              );
                            }
                            return;
                          }
                          if (!context.mounted) return;
                          final newPin = await showPinDialog(
                            context,
                            title: 'Enter new 4-digit PIN',
                          );
                          if (newPin != null && newPin.length == 4) {
                            await repo.saveSetting('edit_pin', newPin);
                            ref.read(editPinProvider.notifier).state = newPin;
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('PIN changed successfully')),
                              );
                            }
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red),
                        label: const Text('Remove PIN',
                            style: TextStyle(color: Colors.red)),
                        onPressed: () async {
                          final oldPin = await showPinDialog(
                            context,
                            title: 'Enter current PIN to remove',
                          );
                          if (oldPin == currentPin) {
                            await repo.saveSetting('edit_pin', '');
                            ref.read(editPinProvider.notifier).state = null;
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('PIN removed')),
                              );
                            }
                          } else if (oldPin != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Incorrect current PIN')),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                const Divider(height: 24),
                Center(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.audio_file_outlined),
                    label: const Text('Audio check'),
                    onPressed: () => _showAudioCheckDialog(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }),
  );
}

Future<String?> showPinDialog(
  BuildContext context, {
  required String title,
  String hint = '4 digits',
}) async {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        obscureText: true,
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

Future<void> _showAudioCheckDialog(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(repositoryProvider);
  final audio = ref.read(audioServiceProvider);

  showDialog<void>(
    context: context,
    builder: (ctx) => FutureBuilder<List<Item>>(
      future: repo.allItems(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const AlertDialog(
            content: SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final allItems = snapshot.data!;
        return FutureBuilder<List<Item>>(
          future: () async {
            final missing = <Item>[];
            for (final item in allItems) {
              if (!await audio.hasClip(item)) {
                missing.add(item);
              }
            }
            return missing;
          }(),
          builder: (context, missingSnap) {
            if (!missingSnap.hasData) {
              return const AlertDialog(
                content: SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }
            final missing = missingSnap.data!;
            final total = allItems.length;
            final haveAudio = total - missing.length;

            return AlertDialog(
              title: Text('$haveAudio of $total have audio'),
              content: SizedBox(
                width: double.maxFinite,
                child: missing.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'All items have playable audio clips!',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: missing.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final item = missing[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.labelAm,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: item.labelEn != null
                                ? Text(item.labelEn!)
                                : null,
                            leading: const Icon(Icons.volume_off,
                                color: Colors.orange),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

void showItemEditScreen(
  BuildContext context,
  WidgetRef ref,
  int categoryId, {
  Item? existingItem,
}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ItemEditScreen(
        categoryId: categoryId,
        existingItem: existingItem,
      ),
    ),
  );
}

/// Backward compatibility forwarders.
Future<void> showAddItemDialog(BuildContext context, WidgetRef ref) async {
  final categoryId = ref.read(selectedCategoryProvider) ??
      ref.read(categoriesProvider).valueOrNull?.firstOrNull?.id;
  if (categoryId == null) return;
  showItemEditScreen(context, ref, categoryId);
}

Future<void> confirmDeleteItem(
    BuildContext context, WidgetRef ref, int itemId, int categoryId) async {
  final item = await ref.read(repositoryProvider).getItem(itemId);
  if (item != null && context.mounted) {
    showItemEditScreen(context, ref, categoryId, existingItem: item);
  }
}

class ItemEditScreen extends ConsumerStatefulWidget {
  const ItemEditScreen({
    super.key,
    required this.categoryId,
    this.existingItem,
  });

  final int categoryId;
  final Item? existingItem;

  @override
  ConsumerState<ItemEditScreen> createState() => _ItemEditScreenState();
}

class _ItemEditScreenState extends ConsumerState<ItemEditScreen> {
  late final TextEditingController _amController;
  late final TextEditingController _enController;
  String? _amError;

  String? _photoPath;
  String? _audioPath;

  // Audio recording & playback state
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  final ImagePicker _picker = ImagePicker();

  bool _isRecording = false;
  bool _isPlayingAudio = false;
  bool _micPermissionDenied = false;
  int _recordSecondsRemaining = 10;
  Timer? _recordTimer;

  // Track original paths to clean up replaced media upon saving
  String? _originalPhotoPath;
  String? _originalAudioPath;

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _amController = TextEditingController(text: item?.labelAm ?? '');
    _enController = TextEditingController(text: item?.labelEn ?? '');
    _photoPath = item?.symbolPath;
    _audioPath = item?.audioPath;
    _originalPhotoPath = item?.symbolPath;
    _originalAudioPath = item?.audioPath;

    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _isPlayingAudio = false);
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _amController.dispose();
    _enController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source);
      if (picked == null) return;

      // Save to media store
      final savedPath = await MediaStore.saveImage(File(picked.path));

      // If user had already replaced a photo in this session, clean up the intermediate one
      if (_photoPath != null && _photoPath != _originalPhotoPath) {
        await MediaStore.deleteFile(_photoPath);
      }

      setState(() => _photoPath = savedPath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<void> _removePhoto() async {
    if (_photoPath != null && _photoPath != _originalPhotoPath) {
      await MediaStore.deleteFile(_photoPath);
    }
    setState(() => _photoPath = null);
  }

  Future<void> _startRecording() async {
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        setState(() => _micPermissionDenied = true);
        return;
      }
      setState(() => _micPermissionDenied = false);

      final path = await MediaStore.newAudioPath();
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );

      setState(() {
        _isRecording = true;
        _recordSecondsRemaining = 10;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_recordSecondsRemaining <= 1) {
          _stopRecording();
        } else {
          setState(() => _recordSecondsRemaining--);
        }
      });
    } catch (e) {
      setState(() => _micPermissionDenied = true);
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    try {
      final path = await _recorder.stop();
      if (path != null && path.isNotEmpty) {
        // If there was an intermediate session recording, delete it
        if (_audioPath != null && _audioPath != _originalAudioPath) {
          await MediaStore.deleteFile(_audioPath);
        }
        setState(() {
          _audioPath = path;
          _isRecording = false;
        });
      } else {
        setState(() => _isRecording = false);
      }
    } catch (_) {
      setState(() => _isRecording = false);
    }
  }

  Future<void> _playAudio() async {
    if (_audioPath == null) return;
    try {
      setState(() => _isPlayingAudio = true);
      await _previewPlayer.play(DeviceFileSource(_audioPath!));
    } catch (_) {
      setState(() => _isPlayingAudio = false);
    }
  }

  Future<void> _stopAudio() async {
    await _previewPlayer.stop();
    setState(() => _isPlayingAudio = false);
  }

  Future<void> _removeAudio() async {
    await _stopAudio();
    if (_audioPath != null && _audioPath != _originalAudioPath) {
      await MediaStore.deleteFile(_audioPath);
    }
    setState(() => _audioPath = null);
  }

  Future<void> _save() async {
    final labelAm = _amController.text.trim();
    if (labelAm.isEmpty) {
      setState(() => _amError = 'Amharic label is required');
      return;
    }
    setState(() => _amError = null);

    final labelEn =
        _enController.text.trim().isEmpty ? null : _enController.text.trim();
    final repo = ref.read(repositoryProvider);

    if (widget.existingItem == null) {
      // Adding new custom item
      await repo.addCustomItem(
        categoryId: widget.categoryId,
        labelAm: labelAm,
        labelEn: labelEn,
        symbolPath: _photoPath,
        audioPath: _audioPath,
      );
    } else {
      // Editing existing item
      final item = widget.existingItem!;
      // Clean up previous files if replaced
      if (_originalPhotoPath != null && _originalPhotoPath != _photoPath) {
        await MediaStore.deleteFile(_originalPhotoPath);
      }
      if (_originalAudioPath != null && _originalAudioPath != _audioPath) {
        await MediaStore.deleteFile(_originalAudioPath);
      }

      await repo.updateCustomItem(
        item.id,
        labelAm,
        labelEn,
        _photoPath,
        _audioPath,
      );
    }

    ref.invalidate(itemsProvider(widget.categoryId));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this item?'),
        content: const Text('This will delete the item, photo, and voice clip.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final item = widget.existingItem;
    if (item != null) {
      await MediaStore.deleteFile(item.symbolPath);
      await MediaStore.deleteFile(item.audioPath);
      await ref.read(repositoryProvider).deleteCustomItem(item.id);
      ref.invalidate(itemsProvider(widget.categoryId));
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Item' : 'Add Item'),
        actions: [
          if (isEditing)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              tooltip: 'Delete item',
              onPressed: _delete,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Amharic Label Field
            TextField(
              controller: _amController,
              autofocus: !isEditing,
              decoration: InputDecoration(
                labelText: 'Amharic label *',
                errorText: _amError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_amError != null) setState(() => _amError = null);
              },
            ),
            const SizedBox(height: 16),

            // English Label Field
            TextField(
              controller: _enController,
              decoration: const InputDecoration(
                labelText: 'English label (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),

            // Photo Section
            const Text('Photo / Symbol',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _photoPath != null && File(_photoPath!).existsSync()
                      ? Image.file(File(_photoPath!), fit: BoxFit.cover)
                      : const Icon(Icons.image_outlined,
                          size: 48, color: Colors.grey),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                        onPressed: () => _pickImage(ImageSource.gallery),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Camera'),
                        onPressed: () => _pickImage(ImageSource.camera),
                      ),
                      if (_photoPath != null) ...[
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: _removePhoto,
                          child: const Text('Remove photo',
                              style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Voice Section
            const Text('Voice Recording',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            if (_micPermissionDenied)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Microphone permission denied. Item can still be saved without audio.',
                  style: TextStyle(color: Colors.orange, fontSize: 13),
                ),
              ),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                children: [
                  if (_isRecording)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.fiber_manual_record,
                            color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Recording... ($_recordSecondsRemaining s remaining)',
                          style: const TextStyle(
                              color: Colors.red, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!_isRecording)
                        FilledButton.icon(
                          icon: Icon(_audioPath == null
                              ? Icons.mic
                              : Icons.replay),
                          label: Text(_audioPath == null
                              ? 'Record voice'
                              : 'Re-record'),
                          onPressed: _startRecording,
                        )
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: Colors.red),
                          icon: const Icon(Icons.stop),
                          label: const Text('Stop recording'),
                          onPressed: _stopRecording,
                        ),
                      if (_audioPath != null && !_isRecording) ...[
                        OutlinedButton.icon(
                          icon: Icon(_isPlayingAudio
                              ? Icons.stop
                              : Icons.play_arrow),
                          label: Text(_isPlayingAudio ? 'Stop' : 'Play back'),
                          onPressed:
                              _isPlayingAudio ? _stopAudio : _playAudio,
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.red),
                          label: const Text('Delete audio',
                              style: TextStyle(color: Colors.red)),
                          onPressed: _removeAudio,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Save Button
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              onPressed: _save,
              child: const Text('Save Item', style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}
