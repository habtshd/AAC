import 'package:flutter/material.dart';

import '../services/asset_registry.dart';
import '../services/audio_service.dart';
import 'communicator_responsive.dart';
import 'symbol_widget.dart';

/// Displays existing bundled symbol images (`assets/symbols/`) and returns the
/// selected relative asset path (e.g. `symbols/phone.png`), or `null` if cancelled.
Future<String?> showExistingImagePicker(
  BuildContext context, {
  required AssetRegistry registry,
  String? currentPath,
  required bool highContrast,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _ExistingImagePickerDialog(
      registry: registry,
      currentPath: currentPath,
      highContrast: highContrast,
    ),
  );
}

/// Displays existing bundled audio files (`assets/audio/<lang>/`), supports
/// offline playback preview, and returns the selected relative path, or `null`.
Future<String?> showExistingAudioPicker(
  BuildContext context, {
  required AssetRegistry registry,
  required AudioService audioService,
  String language = 'am',
  String? currentPath,
  required bool highContrast,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _ExistingAudioPickerDialog(
      registry: registry,
      audioService: audioService,
      language: language,
      currentPath: currentPath,
      highContrast: highContrast,
    ),
  );
}

class _ExistingImagePickerDialog extends StatefulWidget {
  const _ExistingImagePickerDialog({
    required this.registry,
    required this.currentPath,
    required this.highContrast,
  });

  final AssetRegistry registry;
  final String? currentPath;
  final bool highContrast;

  @override
  State<_ExistingImagePickerDialog> createState() =>
      _ExistingImagePickerDialogState();
}

class _ExistingImagePickerDialogState
    extends State<_ExistingImagePickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<String>> _imagesFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _imagesFuture = _loadSymbols();
  }

  Future<List<String>> _loadSymbols() async {
    final all = await widget.registry.listBundledImages();
    return all
        .where((p) => p.startsWith('symbols/'))
        .toList(growable: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final border = hc ? Colors.white54 : const Color(0xFFE2E8F0);

    return AlertDialog(
      key: const Key('existing_image_picker_dialog'),
      backgroundColor: surface,
      title: Text(
        'Select Existing Image',
        style: TextStyle(
          fontFamily: 'Menbere',
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('existing_image_search_field'),
              controller: _searchController,
              style: TextStyle(fontFamily: 'Menbere', color: textColor),
              decoration: InputDecoration(
                hintText: 'Filter by image name...',
                hintStyle: TextStyle(fontFamily: 'Menbere', color: muted),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _imagesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Failed to load images: ${snapshot.error}',
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                    );
                  }
                  final all = snapshot.data ?? const <String>[];
                  final filtered = _query.isEmpty
                      ? all
                      : all
                          .where((p) => p.toLowerCase().contains(_query))
                          .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        'No matching existing images found.',
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                    );
                  }
                  return GridView.builder(
                    itemCount: filtered.length,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 120,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.9,
                    ),
                    itemBuilder: (context, index) {
                      final path = filtered[index];
                      final fileName = path.split('/').last;
                      final slug = fileName.split('.').first;
                      final selected = widget.currentPath == path;
                      return Material(
                        color: selected
                            ? (hc
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFEFF6FF))
                            : surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: selected
                                ? (hc ? Colors.white : const Color(0xFF2563EB))
                                : border,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: InkWell(
                          key: Key('pick_image_$slug'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(context).pop(path),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              children: [
                                Expanded(
                                  child: AacSymbol(
                                    path: path,
                                    slug: slug,
                                    size: 56,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text('Cancel', style: TextStyle(fontFamily: 'Menbere', color: textColor)),
        ),
      ],
    );
  }
}

class _ExistingAudioPickerDialog extends StatefulWidget {
  const _ExistingAudioPickerDialog({
    required this.registry,
    required this.audioService,
    required this.language,
    required this.currentPath,
    required this.highContrast,
  });

  final AssetRegistry registry;
  final AudioService audioService;
  final String language;
  final String? currentPath;
  final bool highContrast;

  @override
  State<_ExistingAudioPickerDialog> createState() =>
      _ExistingAudioPickerDialogState();
}

class _ExistingAudioPickerDialogState
    extends State<_ExistingAudioPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<String>> _audioFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _audioFuture = _loadAudio();
  }

  Future<List<String>> _loadAudio() async {
    final all = await widget.registry.listBundledAudio();
    final prefix = 'audio/${widget.language}/';
    final scoped = all.where((p) => p.startsWith(prefix)).toList(growable: false);
    if (scoped.isNotEmpty) return scoped;
    return all.where((p) => p.startsWith('audio/am/')).toList(growable: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final border = hc ? Colors.white54 : const Color(0xFFE2E8F0);

    return AlertDialog(
      key: const Key('existing_audio_picker_dialog'),
      backgroundColor: surface,
      title: Text(
        'Select Existing Audio (${widget.language.toUpperCase()})',
        style: TextStyle(
          fontFamily: 'Menbere',
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('existing_audio_search_field'),
              controller: _searchController,
              style: TextStyle(fontFamily: 'Menbere', color: textColor),
              decoration: InputDecoration(
                hintText: 'Filter by audio filename...',
                hintStyle: TextStyle(fontFamily: 'Menbere', color: muted),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _audioFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Failed to load audio files: ${snapshot.error}',
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                    );
                  }
                  final all = snapshot.data ?? const <String>[];
                  final filtered = _query.isEmpty
                      ? all
                      : all
                          .where((p) => p.toLowerCase().contains(_query))
                          .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        'No matching existing audio files found.',
                        style: TextStyle(fontFamily: 'Menbere', color: muted),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: border),
                    itemBuilder: (context, index) {
                      final path = filtered[index];
                      final fileName = path.split('/').last;
                      final slug = fileName.split('.').first;
                      final selected = widget.currentPath == path;
                      return ListTile(
                        key: Key('pick_audio_$slug'),
                        dense: true,
                        selected: selected,
                        title: Text(
                          fileName,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: textColor,
                          ),
                        ),
                        subtitle: Text(
                          path,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: 11,
                            color: muted,
                          ),
                        ),
                        trailing: Wrap(
                          spacing: 6,
                          children: [
                            OutlinedButton(
                              key: Key('preview_audio_$slug'),
                              onPressed: () => widget.audioService.playSinglePath(
                                path,
                                displayLabel: fileName,
                                languageOverride: widget.language,
                              ),
                              child: const Text(
                                'Play',
                                style: TextStyle(fontFamily: 'Menbere'),
                              ),
                            ),
                            FilledButton(
                              key: Key('select_audio_$slug'),
                              onPressed: () => Navigator.of(context).pop(path),
                              child: const Text(
                                'Use',
                                style: TextStyle(fontFamily: 'Menbere'),
                              ),
                            ),
                          ],
                        ),
                        onTap: () => Navigator.of(context).pop(path),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text('Cancel', style: TextStyle(fontFamily: 'Menbere', color: textColor)),
        ),
      ],
    );
  }
}
