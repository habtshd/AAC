import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/asset_registry.dart';
import '../services/audio_service.dart';
import 'caregiver_ui.dart';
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

class _ImageCategoryMeta {
  const _ImageCategoryMeta(this.key, this.label);
  final String key;
  final String label;
}

const List<_ImageCategoryMeta> _imageCategoryOrder = <_ImageCategoryMeta>[
  _ImageCategoryMeta('all', 'All'),
  _ImageCategoryMeta('food', 'Food'),
  _ImageCategoryMeta('people', 'People'),
  _ImageCategoryMeta('animals', 'Animals'),
  _ImageCategoryMeta('objects', 'Objects'),
  _ImageCategoryMeta('places', 'Places'),
  _ImageCategoryMeta('feelings', 'Feelings'),
  _ImageCategoryMeta('body', 'Body Parts'),
  _ImageCategoryMeta('greetings', 'Greetings & Responses'),
  _ImageCategoryMeta('other', 'Other'),
];

String _normalizeImageCategory(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'food':
    case 'requests_food':
      return 'food';
    case 'people':
      return 'people';
    case 'animals':
    case 'requests_animals':
      return 'animals';
    case 'objects':
    case 'things':
    case 'requests_objects':
      return 'objects';
    case 'places':
      return 'places';
    case 'feelings':
      return 'feelings';
    case 'body':
    case 'requests_pain':
      return 'body';
    case 'greetings':
    case 'responses':
    case 'phrases':
    case 'home':
      return 'greetings';
    default:
      return 'other';
  }
}

class _ExistingImagePickerDialogState
    extends State<_ExistingImagePickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<String>> _imagesFuture;
  Map<String, Set<String>> _pathCategories = const <String, Set<String>>{};
  String _query = '';
  String _selectedCategory = 'all';

  @override
  void initState() {
    super.initState();
    _imagesFuture = _loadSymbols();
  }

  Future<List<String>> _loadSymbols() async {
    final all = (await widget.registry.listBundledImages())
        .where((p) => p.startsWith('symbols/'))
        .toList(growable: false);
    _loadCategoryMap(all);
    return all;
  }

  Future<void> _loadCategoryMap(List<String> all) async {
    final allSet = all.toSet();
    final pathCategories = <String, Set<String>>{};

    void recordEntry(Map<dynamic, dynamic> entry, {String? fallbackCategory}) {
      final rawImg = entry['symbol'] ?? entry['image_path'] ?? entry['image'];
      final slug = entry['slug']?.toString().trim();
      final candidate = (rawImg is String && rawImg.trim().isNotEmpty)
          ? rawImg.trim()
          : (slug != null && slug.isNotEmpty ? 'symbols/$slug.png' : null);
      if (candidate == null || !allSet.contains(candidate)) return;
      final bucket = _normalizeImageCategory(
        entry['communicator_category']?.toString() ?? fallbackCategory,
      );
      pathCategories.putIfAbsent(candidate, () => <String>{}).add(bucket);
      if (fallbackCategory != null) {
        pathCategories[candidate]!
            .add(_normalizeImageCategory(fallbackCategory));
      }
    }

    try {
      final rawJson = await rootBundle.loadString('assets/seed/vocabulary.json');
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        final cats = decoded['categories'];
        if (cats is List) {
          for (final cat in cats) {
            if (cat is! Map) continue;
            final catSlug = cat['slug']?.toString();
            final items = cat['items'];
            if (items is List) {
              for (final item in items) {
                if (item is Map) {
                  recordEntry(item, fallbackCategory: catSlug);
                }
              }
            }
          }
        }
        final tiles = decoded['communicator_tiles'];
        if (tiles is List) {
          for (final tile in tiles) {
            if (tile is Map) {
              recordEntry(tile);
            }
          }
        }
      }
    } catch (_) {}

    for (final p in all) {
      final cats = pathCategories[p];
      if (cats == null || cats.isEmpty) {
        pathCategories[p] = <String>{'other'};
      }
    }

    if (mounted) {
      setState(() => _pathCategories = pathCategories);
    }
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

    return cgAlertDialog(
      key: const Key('existing_image_picker_dialog'),
      backgroundColor: surface,
      title: Text(
        'Select Existing Image',
        style: TextStyle(
          fontFamily: 'Menbere',
          fontWeight: FontWeight.w800,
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
              decoration: cgInput(
                hint: 'Search images...',
                hintColor: muted,
                icon: Icons.search,
                hc: hc,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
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

                  int countFor(String key) {
                    if (key == 'all') return all.length;
                    return all
                        .where(
                          (p) => (_pathCategories[p] ?? const <String>{})
                              .contains(key),
                        )
                        .length;
                  }

                  final visibleCats = _imageCategoryOrder
                      .where((c) => c.key == 'all' || countFor(c.key) > 0)
                      .toList(growable: false);

                  final filtered = all.where((p) {
                    if (_selectedCategory != 'all') {
                      final cats = _pathCategories[p] ?? const <String>{};
                      if (!cats.contains(_selectedCategory)) return false;
                    }
                    if (_query.isNotEmpty &&
                        !p.toLowerCase().contains(_query)) {
                      return false;
                    }
                    return true;
                  }).toList(growable: false);

                  return Column(
                    children: [
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: visibleCats.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 6),
                          itemBuilder: (_, idx) {
                            final cat = visibleCats[idx];
                            final selected = _selectedCategory == cat.key;
                            final count = countFor(cat.key);
                            return InkWell(
                              key: Key('image_cat_chip_${cat.key}'),
                              borderRadius: BorderRadius.circular(999),
                              onTap: () =>
                                  setState(() => _selectedCategory = cat.key),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? (hc
                                          ? Colors.white
                                          : Theme.of(context).colorScheme.primary)
                                      : (hc
                                          ? const Color(0xFF1F2937)
                                          : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: selected
                                        ? (hc
                                            ? Colors.white
                                            : Theme.of(context).colorScheme.primary)
                                        : Colors.transparent,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${cat.label} ($count)',
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: selected
                                        ? (hc ? Colors.black : Colors.white)
                                        : textColor,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  'No matching existing images found.',
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    color: muted,
                                  ),
                                ),
                              )
                            : GridView.builder(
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
                                            : Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.10))
                                        : (hc
                                            ? surface
                                            : Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.04)),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      side: BorderSide(
                                        color: selected
                                            ? (hc
                                                ? Colors.white
                                                : Theme.of(context)
                                                    .colorScheme
                                                    .primary)
                                            : (hc ? border : Colors.transparent),
                                        width: selected ? 2 : 1,
                                      ),
                                    ),
                                    child: InkWell(
                                      key: Key('pick_image_$slug'),
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: () =>
                                          Navigator.of(context).pop(path),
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
                              ),
                      ),
                    ],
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

    return cgAlertDialog(
      key: const Key('existing_audio_picker_dialog'),
      backgroundColor: surface,
      title: Text(
        'Select Existing Audio (${widget.language.toUpperCase()})',
        style: TextStyle(
          fontFamily: 'Menbere',
          fontWeight: FontWeight.w800,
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
              decoration: cgInput(
                hint: 'Search audio...',
                hintColor: muted,
                icon: Icons.search,
                hc: hc,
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
                  final scheme = Theme.of(context).colorScheme;
                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final path = filtered[index];
                      final fileName = path.split('/').last;
                      final slug = fileName.split('.').first;
                      final selected = widget.currentPath == path;
                      return Material(
                        color: selected
                            ? scheme.primary.withValues(alpha: 0.10)
                            : scheme.primary.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          key: Key('pick_audio_$slug'),
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.of(context).pop(path),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            child: Row(
                              children: [
                                cgBadge(
                                  color: scheme.primary,
                                  icon: selected
                                      ? Icons.check_circle_rounded
                                      : Icons.audiotrack_outlined,
                                  size: 38,
                                  radius: 12,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        fileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: textColor,
                                        ),
                                      ),
                                      Text(
                                        path,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontSize: 11,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton.filledTonal(
                                  key: Key('preview_audio_$slug'),
                                  tooltip: 'Play',
                                  onPressed: () => widget.audioService.playSinglePath(
                                    path,
                                    displayLabel: fileName,
                                    languageOverride: widget.language,
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                ),
                                const SizedBox(width: 4),
                                FilledButton(
                                  key: Key('select_audio_$slug'),
                                  onPressed: () => Navigator.of(context).pop(path),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text(
                                    'Use',
                                    style: TextStyle(fontFamily: 'Menbere'),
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
