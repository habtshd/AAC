import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/bundled_sentences.dart';
import '../services/bundled_sentences_en.dart';
import '../services/bundled_sentences_i18n.dart';
import 'communicator_responsive.dart';
import 'communicator_widgets.dart';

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
  String _selectedTopic = 'all';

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

  bool _matchesTopic(String sentenceAm, List<Item> allItems) {
    if (_selectedTopic == 'all') return true;
    if (_selectedTopic == 'question') {
      return sentenceAm.startsWith('የት') ||
          sentenceAm.startsWith('ምን') ||
          sentenceAm.startsWith('መቼ') ||
          sentenceAm.startsWith('ማን') ||
          sentenceAm.startsWith('ለምን') ||
          sentenceAm.startsWith('እንዴት') ||
          sentenceAm.contains(' የት ');
    }
    if (_selectedTopic == 'place' && sentenceAm.startsWith('ወደ ')) {
      return true;
    }
    if (_selectedTopic == 'body' &&
        (sentenceAm.contains('አመመኝ') ||
            sentenceAm.contains('ትኩሳት') ||
            sentenceAm.contains('ህመም') ||
            sentenceAm.contains('መርፌ') ||
            sentenceAm.contains('ፋሻ'))) {
      return true;
    }
    for (final item in allItems) {
      if (item.wordType == _selectedTopic &&
          sentenceAm.contains(item.labelAm.trim())) {
        return true;
      }
    }
    return false;
  }

  String _topicLabel(({String id, String en, String am, String om, String ti}) t) =>
      switch (widget.language) {
        'en' => t.en,
        'om' => t.om,
        'ti' => t.ti,
        _ => t.am,
      };

  @override
  Widget build(BuildContext context) {
    final allItems = ref.watch(allItemsProvider).valueOrNull ?? const <Item>[];
    final lang = widget.language;
    final hc = widget.highContrast;

    final bundledTiles = <CommunicationTile>[];
    if (_selectedTopic == 'all') {
      bundledTiles.addAll(widget.customPhraseTiles);
    }

    int idx = 0;
    for (final entry in kBundledSentenceAudio.entries) {
      final am = entry.key;
      if (_matchesTopic(am, allItems)) {
        final rel = entry.value;
        bundledTiles.add(
          CommunicationTile(
            tileKey: 'phrase_$idx',
            slug: 'phrase_$idx',
            labelEn: kBundledSentenceEn[am] ?? am,
            labelAm: am,
            labelOm: kBundledSentenceOm[am] ?? am,
            labelTi: kBundledSentenceTi[am] ?? am,
            placeholderSymbol: true,
            audioByLang: <String, String>{
              'am': rel,
              if (rel.startsWith('audio/am/')) ...<String, String>{
                'en': 'audio/en/${rel.substring(9)}',
                'om': 'audio/om/${rel.substring(9)}',
                'ti': 'audio/ti/${rel.substring(9)}',
              },
            },
            communicatorCategory: 'phrases',
            templateType: 'response',
            oneTap: true,
          ),
        );
      }
      idx++;
    }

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
                    : Color(CommunicatorPalette.neutralColor),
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
          child: bundledTiles.isEmpty
              ? Center(
                  child: Text(
                    CommunicatorStrings(lang).emptyCategory,
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: widget.spec.baseLabelFontSize,
                      color: CommunicatorPalette.mutedText(highContrast: hc),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final cols =
                        widget.spec.computeCategoryColumns(constraints.maxWidth);
                    final tileW = (constraints.maxWidth -
                            (cols - 1) * widget.spec.gridSpacing) /
                        cols;
                    final tileH = widget.spec.computeTileHeight(tileW);

                    return GridView.builder(
                      key: const Key('phrases_tiles_grid'),
                      itemCount: bundledTiles.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: widget.spec.gridSpacing,
                        mainAxisSpacing: widget.spec.gridSpacing,
                        mainAxisExtent: tileH,
                      ),
                      itemBuilder: (context, i) {
                        final tile = bundledTiles[i];
                        final missingTranslation =
                            tile.isCustom && tile.needsTranslation(lang);
                        final missingRec =
                            tile.isCustom && !tile.hasRecordingFor(lang);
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
                          onActivate: () => widget.onTapTile(tile),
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
