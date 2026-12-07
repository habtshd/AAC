import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tile_repository.dart';
import '../providers.dart';
import 'communicator_responsive.dart';
import 'communicator_widgets.dart';

final communicatorBundledPhrasesProvider = FutureProvider.family<
    List<CommunicationTile>,
    ({String topic, bool includeHidden})>((ref, args) {
  return ref.watch(tileRepositoryProvider).getBundledPhraseTiles(
        topic: args.topic,
        includeHidden: args.includeHidden,
      );
});

/// Communicator-mode Phrases view (icon-free, responsive grid, combines
/// custom phrases and bundled `sent_*` phrases).
class PhrasesCategoryView extends ConsumerStatefulWidget {
  const PhrasesCategoryView({
    super.key,
    required this.spec,
    required this.language,
    required this.highContrast,
    required this.editMode,
    required this.touchDelayMs,
    required this.selectedKey,
    required this.customPhraseTiles,
    required this.onTapTile,
  });

  final CommunicatorLayoutSpec spec;
  final String language;
  final bool highContrast;
  final bool editMode;
  final int touchDelayMs;
  final String? selectedKey;
  final List<CommunicationTile> customPhraseTiles;
  final void Function(CommunicationTile tile) onTapTile;

  @override
  ConsumerState<PhrasesCategoryView> createState() =>
      _PhrasesCategoryViewState();
}

class _PhrasesCategoryViewState extends ConsumerState<PhrasesCategoryView> {
  final ScrollController _scrollController = ScrollController();
  String _selectedTopic = 'all';
  String? _lastScrolledKey;
  int _lastCols = 1;
  double _lastRowExtent = 100.0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleScrollToSelected(List<CommunicationTile> combinedTiles) {
    final targetKey = widget.selectedKey;
    if (targetKey == null) {
      _lastScrolledKey = null;
      return;
    }
    if (targetKey == _lastScrolledKey) return;
    final idx = combinedTiles.indexWhere((t) => t.tileKey == targetKey);
    if (idx < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final cols = _lastCols < 1 ? 1 : _lastCols;
      final row = idx ~/ cols;
      final rawOffset = row * _lastRowExtent - _lastRowExtent * 0.5;
      final maxScroll = _scrollController.position.maxScrollExtent;
      final targetOffset = rawOffset.clamp(0.0, maxScroll);
      _lastScrolledKey = targetKey;
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  static const List<({String id, String en, String am, String om, String ti})>
      _topics = [
    (id: 'all', en: 'All', am: 'ሁሉም', om: 'Hunda', ti: 'ኩሉ'),
    (id: 'food', en: 'Food', am: 'ምግብ', om: 'Nyaata', ti: 'መግቢ'),
    (id: 'place', en: 'Places', am: 'ቦታዎች', om: 'Bakkaalee', ti: 'ቦታታት'),
    (id: 'feeling', en: 'Feelings', am: 'ስሜቶች', om: 'Miira', ti: 'ስምዒታት'),
    (id: 'body', en: 'Pain / Body', am: 'ሰውነት', om: 'Qaama', ti: 'ኣካላት'),
    (id: 'person', en: 'People', am: 'ሰዎች', om: 'Namoota', ti: 'ሰባት'),
    (id: 'verb', en: 'Actions', am: 'ተግባራት', om: 'Gocha', ti: 'ተግባራት'),
    (id: 'object', en: 'Objects', am: 'ነገሮች', om: 'Wantoota', ti: 'ነገራት'),
    (id: 'animal', en: 'Animals', am: 'እንስሳት', om: 'Bineensota', ti: 'እንስሳታት'),
    (id: 'question', en: 'Questions', am: 'ጥያቄዎች', om: 'Gaaffii', ti: 'ሕቶታት'),
  ];

  String _topicLabel(({String id, String en, String am, String om, String ti}) t) =>
      switch (widget.language) {
        'en' => t.en,
        'om' => t.om,
        'ti' => t.ti,
        _ => t.am,
      };

  @override
  Widget build(BuildContext context) {
    final bundledAsync = ref.watch(
      communicatorBundledPhrasesProvider((
        topic: _selectedTopic,
        includeHidden: widget.editMode,
      )),
    );
    final lang = widget.language;
    final hc = widget.highContrast;

    final chipSurface = hc ? const Color(0xFF1A1A1A) : Colors.white;
    final chipBorder = hc ? Colors.white54 : const Color(0xFFD5DCE6);

    return Column(
      key: const Key('phrases_category_view'),
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _topics.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final t = _topics[i];
              final selected = _selectedTopic == t.id;
              return ChoiceChip(
                key: Key('phrases_topic_${t.id}'),
                showCheckmark: false,
                selected: selected,
                selectedColor: hc
                    ? Colors.white
                    : const Color(CommunicatorPalette.neutralColor),
                backgroundColor: chipSurface,
                side: BorderSide(color: selected ? Colors.transparent : chipBorder),
                label: Text(
                  _topicLabel(t),
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? (hc ? Colors.black : Colors.white)
                        : CommunicatorPalette.primaryText(highContrast: hc),
                  ),
                ),
                onSelected: (_) => setState(() => _selectedTopic = t.id),
              );
            },
          ),
        ),
        SizedBox(height: widget.spec.gridSpacing),
        Expanded(
          child: bundledAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('$err')),
            data: (bundled) {
              final combinedTiles = <CommunicationTile>[
                if (_selectedTopic == 'all') ...widget.customPhraseTiles,
                ...bundled,
              ];
              if (widget.selectedKey != null &&
                  _selectedTopic != 'all' &&
                  !combinedTiles.any((t) => t.tileKey == widget.selectedKey)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _selectedTopic != 'all') {
                    setState(() => _selectedTopic = 'all');
                  }
                });
              }
              if (combinedTiles.isEmpty) {
                return Center(
                  child: Text(
                    CommunicatorStrings(lang).emptyCategory,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: widget.spec.baseLabelFontSize,
                      color: CommunicatorPalette.mutedText(highContrast: hc),
                    ),
                  ),
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final cols =
                      widget.spec.computeCategoryColumns(constraints.maxWidth);
                  final tileW = (constraints.maxWidth -
                          (cols - 1) * widget.spec.gridSpacing) /
                      cols;
                  final tileH = widget.spec.computeTileHeight(tileW);
                  _lastCols = cols;
                  _lastRowExtent = tileH + widget.spec.gridSpacing;
                  _scheduleScrollToSelected(combinedTiles);

                  return GridView.builder(
                    key: const Key('phrases_tiles_grid'),
                    controller: _scrollController,
                    itemCount: combinedTiles.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: widget.spec.gridSpacing,
                      mainAxisSpacing: widget.spec.gridSpacing,
                      mainAxisExtent: tileH,
                    ),
                    itemBuilder: (context, i) {
                      final tile = combinedTiles[i];
                      final missingTranslation =
                          (tile.isCustom || tile.hasOverride) &&
                              tile.needsTranslation(lang);
                      final missingRec = (tile.isCustom || tile.hasOverride) &&
                          !tile.hasRecordingFor(lang);
                      return CommunicatorTileCard(
                        key: Key('item_tile_${tile.tileKey}'),
                        tileKey: tile.tileKey,
                        slug: tile.slug,
                        label: tile.displayLabel(lang),
                        imagePath: tile.imagePath,
                        isPlaceholder: tile.placeholderSymbol ||
                            (tile.imagePath?.isEmpty ?? true),
                        showOneTapDot: true,
                        isSelected: widget.selectedKey == tile.tileKey,
                        categoryColorValue: CommunicatorPalette.neutralColor,
                        highContrast: hc,
                        labelFontSize: widget.spec.baseLabelFontSize,
                        minTouchTarget: widget.spec.minTileSize,
                        touchDelayMs: widget.touchDelayMs,
                        editMode: widget.editMode,
                        needsTranslationBadge:
                            widget.editMode && missingTranslation,
                        noRecordingBadge: widget.editMode && missingRec,
                        isHiddenTile: tile.isHidden,
                        isFavoriteTile: tile.isFavorite,
                        isEditedTile: widget.editMode && tile.hasOverride,
                        onActivate: () => widget.onTapTile(tile),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
