import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/bundled_sentences.dart';
import '../services/bundled_sentences_en.dart';
import '../services/bundled_sentences_i18n.dart';
import '../services/sentence_builder.dart';
import 'communicator_responsive.dart';
import 'communicator_widgets.dart';
import 'settings_screen.dart';

enum CommunicatorPageKind {
  home,
  requests,
  category,
  phrases,
  favorites,
}

@immutable
class CommunicatorRoute {
  const CommunicatorRoute({
    required this.kind,
    required this.slug,
    required this.colorValue,
    this.titlesByLang = const <String, String>{},
  });

  const CommunicatorRoute.home()
      : kind = CommunicatorPageKind.home,
        slug = 'home',
        colorValue = CommunicatorPalette.neutralColor,
        titlesByLang = const <String, String>{};

  final CommunicatorPageKind kind;
  final String slug;
  final int colorValue;
  final Map<String, String> titlesByLang;

  String titleFor(String language) =>
      titlesByLang[language] ?? titlesByLang['en'] ?? titlesByLang['am'] ?? slug;
}

class CommunicatorNavNotifier extends Notifier<List<CommunicatorRoute>> {
  @override
  List<CommunicatorRoute> build() => const <CommunicatorRoute>[
        CommunicatorRoute.home(),
      ];

  void pushRoute(CommunicatorRoute route) {
    state = <CommunicatorRoute>[...state, route];
  }

  void popRoute() {
    if (state.length > 1) {
      state = state.sublist(0, state.length - 1);
    }
  }

  void resetHome() {
    state = const <CommunicatorRoute>[CommunicatorRoute.home()];
  }
}

final communicatorNavProvider =
    NotifierProvider<CommunicatorNavNotifier, List<CommunicatorRoute>>(
  CommunicatorNavNotifier.new,
);

@immutable
class CommunicatorSentenceState {
  const CommunicatorSentenceState({
    this.text = '',
    this.builtSentence,
    this.activeTile,
    this.selectedKey,
  });

  final String text;
  final BuiltSentence? builtSentence;
  final CommunicationTile? activeTile;
  final String? selectedKey;
}

class CommunicatorSentenceNotifier extends Notifier<CommunicatorSentenceState> {
  @override
  CommunicatorSentenceState build() => const CommunicatorSentenceState();

  void setSentence({
    required String text,
    BuiltSentence? builtSentence,
    CommunicationTile? activeTile,
    String? selectedKey,
  }) {
    state = CommunicatorSentenceState(
      text: text,
      builtSentence: builtSentence,
      activeTile: activeTile,
      selectedKey: selectedKey,
    );
  }

  void clear() {
    state = const CommunicatorSentenceState();
  }
}

final communicatorSentenceProvider =
    NotifierProvider<CommunicatorSentenceNotifier, CommunicatorSentenceState>(
  CommunicatorSentenceNotifier.new,
);

final communicatorHomeCategoriesProvider =
    FutureProvider<List<CommunicatorCategoryTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getHomeCategories();
});

final communicatorRequestsSubtilesProvider =
    FutureProvider<List<CommunicatorCategoryTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getRequestsSubtiles();
});

final communicatorFixedBarTilesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getFixedBottomBarTiles();
});

final communicatorCategoryTilesProvider =
    FutureProvider.family<List<CommunicationTile>, String>((ref, slug) {
  return ref.watch(tileRepositoryProvider).getTilesForCategory(slug);
});

final communicatorFavoritesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getFavoriteTiles();
});

/// Phase 4 response/request-oriented communicator shell:
/// 3 zones (Sentence Bar top, Grid middle, fixed Yes/No/Help bar) adapted to
/// every screen class from phone portrait/landscape to large tablets.
class CommunicatorScreen extends ConsumerWidget {
  const CommunicatorScreen({super.key});

  static const SentenceBuilder _sentenceBuilder = SentenceBuilder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.resolvedLanguage;
    final hc = settings.highContrast;
    final strings = CommunicatorStrings(lang);

    final navStack = ref.watch(communicatorNavProvider);
    final currentRoute =
        navStack.isNotEmpty ? navStack.last : const CommunicatorRoute.home();
    final canPop = navStack.length > 1;

    final sentenceState = ref.watch(communicatorSentenceProvider);
    final isSpeaking = ref.watch(isSpeakingProvider);

    final mediaQuery = MediaQuery.of(context);
    final textScale = mediaQuery.textScaler.scale(1.0);
    final fixedBarAsync = ref.watch(communicatorFixedBarTilesProvider);

    return PopScope(
      canPop: !canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canPop) {
          ref.read(communicatorNavProvider.notifier).popRoute();
        }
      },
      child: Scaffold(
        backgroundColor: CommunicatorPalette.scaffoldBackground(highContrast: hc),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              final spec = CommunicatorLayoutSpec.fromConstraints(
                viewportSize: Size(
                  viewportConstraints.maxWidth,
                  viewportConstraints.maxHeight,
                ),
                preferredColumns: settings.gridColumns,
                textSizeIndex: settings.textSize,
                textScaleFactor: textScale,
              );

              final fixedTiles =
                  fixedBarAsync.valueOrNull ?? const <CommunicationTile>[];
              final yesTile = fixedTiles.isNotEmpty ? fixedTiles[0] : null;
              final noTile = fixedTiles.length > 1 ? fixedTiles[1] : null;
              final helpTile = fixedTiles.length > 2 ? fixedTiles[2] : null;

              Future<void> handleSpeakTile(
                CommunicationTile tile, {
                String? selectedKeyOverride,
              }) async {
                final built = _sentenceBuilder.build(tile, language: lang);
                ref.read(communicatorSentenceProvider.notifier).setSentence(
                      text: built.text,
                      builtSentence: built,
                      activeTile: tile,
                      selectedKey: selectedKeyOverride ?? tile.tileKey,
                    );
                await Future.wait(<Future<void>>[
                  ref.read(communicatorSpeechServiceProvider).speakTile(
                        tile,
                        languageOverride: lang,
                      ),
                  ref.read(tileRepositoryProvider).recordRecent(tile.tileKey),
                ]);
              }

              Future<void> handleOneTapSubtile(
                CommunicatorCategoryTile sub,
              ) async {
                final targetSlug = sub.targetTileSlug;
                if (targetSlug == null || targetSlug.isEmpty) return;
                final repo = ref.read(tileRepositoryProvider);
                final tile = await repo.getTileBySlug(targetSlug) ??
                    await repo.getTileByKey(targetSlug);
                if (tile != null) {
                  await handleSpeakTile(tile, selectedKeyOverride: sub.slug);
                }
              }

              Future<void> handleSpeakSentenceBar() async {
                final current = ref.read(communicatorSentenceProvider);
                if (current.text.trim().isEmpty) return;
                final speech = ref.read(communicatorSpeechServiceProvider);
                final built = current.builtSentence ??
                    BuiltSentence(
                      language: lang,
                      text: current.text,
                      templateType: 'response',
                    );
                await speech.speakSentence(built, tile: current.activeTile);
              }

              void handleClearSentenceBar() {
                ref.read(communicatorSpeechServiceProvider).stop();
                ref.read(communicatorSentenceProvider.notifier).clear();
              }

              Future<void> handleOpenSettings() async {
                final currentPin = ref.read(editPinProvider);
                if (currentPin != null && currentPin.isNotEmpty) {
                  final entered = await showCommunicatorPinDialog(
                    context,
                    strings: strings,
                  );
                  if (!context.mounted) return;
                  if (entered == null) return;
                  if (entered != currentPin) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(strings.pinWrong)));
                    return;
                  }
                }
                if (!context.mounted) return;
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              }

              final middleContent = _buildMiddleZone(
                context: context,
                ref: ref,
                route: currentRoute,
                spec: spec,
                language: lang,
                strings: strings,
                selectedKey: sentenceState.selectedKey,
                highContrast: hc,
                touchDelayMs: settings.touchDelayMs,
                onTapTile: handleSpeakTile,
                onTapOneTapSubtile: handleOneTapSubtile,
              );

              final header = CommunicatorSentenceBar(
                spec: spec,
                strings: strings,
                sentenceText: sentenceState.text,
                canPop: canPop,
                isSpeaking: isSpeaking,
                highContrast: hc,
                screenTitle: canPop ? currentRoute.titleFor(lang) : null,
                onBack: () =>
                    ref.read(communicatorNavProvider.notifier).popRoute(),
                onSpeak: handleSpeakSentenceBar,
                onStop: () => ref.read(communicatorSpeechServiceProvider).stop(),
                onClear: handleClearSentenceBar,
                onSettings: handleOpenSettings,
              );

              Widget buildFixedBar(Axis axis) {
                return CommunicatorYesNoHelpBar(
                  axis: axis,
                  yesLabel: yesTile?.displayLabel(lang) ??
                      (lang == 'en' ? 'Yes' : 'አዎ'),
                  noLabel: noTile?.displayLabel(lang) ??
                      (lang == 'en' ? 'No' : 'አይ'),
                  helpLabel: helpTile?.displayLabel(lang) ??
                      (lang == 'en' ? 'Help' : 'እርዳኝ!'),
                  minButtonSize: spec.minTileSize,
                  labelFontSize: spec.baseLabelFontSize,
                  selectedSlug: sentenceState.selectedKey,
                  highContrast: hc,
                  touchDelayMs: settings.touchDelayMs,
                  onTapYes: () {
                    if (yesTile != null) {
                      handleSpeakTile(yesTile);
                    }
                  },
                  onTapNo: () {
                    if (noTile != null) {
                      handleSpeakTile(noTile);
                    }
                  },
                  onTapHelp: () {
                    if (helpTile != null) {
                      handleSpeakTile(helpTile);
                    }
                  },
                );
              }

              return Center(
                child: ConstrainedBox(
                  key: const Key('communicator_centered_shell'),
                  constraints: BoxConstraints(maxWidth: spec.maxContentWidth),
                  child: Padding(
                    padding: spec.outerPadding,
                    child: spec.isPhoneLandscape
                        ? Column(
                            children: [
                              header,
                              const SizedBox(height: 6),
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(child: middleContent),
                                    SizedBox(width: spec.gridSpacing),
                                    SizedBox(
                                      width: spec.yesNoHelpSideWidth,
                                      child: buildFixedBar(Axis.vertical),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              header,
                              SizedBox(height: spec.gridSpacing),
                              Expanded(child: middleContent),
                              SizedBox(height: spec.gridSpacing),
                              SizedBox(
                                height: spec.yesNoHelpHeight,
                                child: buildFixedBar(Axis.horizontal),
                              ),
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMiddleZone({
    required BuildContext context,
    required WidgetRef ref,
    required CommunicatorRoute route,
    required CommunicatorLayoutSpec spec,
    required String language,
    required CommunicatorStrings strings,
    required String? selectedKey,
    required bool highContrast,
    required int touchDelayMs,
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
    }) onTapTile,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onTapOneTapSubtile,
  }) {
    switch (route.kind) {
      case CommunicatorPageKind.home:
        final homeAsync = ref.watch(communicatorHomeCategoriesProvider);
        return homeAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (categories) => _buildHomeGrid(
            categories: categories,
            ref: ref,
            spec: spec,
            language: language,
            highContrast: highContrast,
            touchDelayMs: touchDelayMs,
          ),
        );

      case CommunicatorPageKind.requests:
        final reqAsync = ref.watch(communicatorRequestsSubtilesProvider);
        return reqAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (subtiles) => _buildRequestsGrid(
            subtiles: subtiles,
            ref: ref,
            spec: spec,
            language: language,
            selectedKey: selectedKey,
            highContrast: highContrast,
            touchDelayMs: touchDelayMs,
            onTapOneTapSubtile: onTapOneTapSubtile,
          ),
        );

      case CommunicatorPageKind.category:
        final tilesAsync = ref.watch(communicatorCategoryTilesProvider(route.slug));
        return tilesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (tiles) => _buildItemGrid(
            tiles: tiles,
            colorValue: route.colorValue,
            spec: spec,
            language: language,
            emptyMessage: strings.emptyCategory,
            selectedKey: selectedKey,
            highContrast: highContrast,
            touchDelayMs: touchDelayMs,
            onTapTile: onTapTile,
          ),
        );

      case CommunicatorPageKind.favorites:
        final favAsync = ref.watch(communicatorFavoritesProvider);
        return favAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (tiles) => _buildItemGrid(
            tiles: tiles,
            colorValue: CommunicatorPalette.neutralColor,
            spec: spec,
            language: language,
            emptyMessage: strings.emptyFavorites,
            selectedKey: selectedKey,
            highContrast: highContrast,
            touchDelayMs: touchDelayMs,
            onTapTile: onTapTile,
          ),
        );

      case CommunicatorPageKind.phrases:
        final phraseTiles = _buildBundledPhraseTiles();
        return _buildItemGrid(
          tiles: phraseTiles,
          colorValue: CommunicatorPalette.neutralColor,
          spec: spec,
          language: language,
          emptyMessage: strings.emptyCategory,
          selectedKey: selectedKey,
          highContrast: highContrast,
          touchDelayMs: touchDelayMs,
          onTapTile: onTapTile,
        );
    }
  }

  Widget _buildHomeGrid({
    required List<CommunicatorCategoryTile> categories,
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required bool highContrast,
    required int touchDelayMs,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = spec.gridSpacing;
        final rowCount = math.max(1, (categories.length / 3).ceil());
        final minNeededHeight =
            rowCount * spec.minTileSize + (rowCount - 1) * gap;
        final canFitWithoutScroll = constraints.maxHeight >= minNeededHeight;

        void openHomeCategory(CommunicatorCategoryTile cat) {
          final nav = ref.read(communicatorNavProvider.notifier);
          final titles = <String, String>{
            'en': cat.en,
            'am': cat.am,
            'om': cat.om,
            'ti': cat.ti,
          };
          if (cat.slug == 'requests') {
            nav.pushRoute(
              CommunicatorRoute(
                kind: CommunicatorPageKind.requests,
                slug: 'requests',
                colorValue: cat.color,
                titlesByLang: titles,
              ),
            );
          } else if (cat.slug == 'phrases') {
            nav.pushRoute(
              CommunicatorRoute(
                kind: CommunicatorPageKind.phrases,
                slug: 'phrases',
                colorValue: cat.color,
                titlesByLang: titles,
              ),
            );
          } else if (cat.slug == 'favorites') {
            nav.pushRoute(
              CommunicatorRoute(
                kind: CommunicatorPageKind.favorites,
                slug: 'favorites',
                colorValue: cat.color,
                titlesByLang: titles,
              ),
            );
          } else {
            nav.pushRoute(
              CommunicatorRoute(
                kind: CommunicatorPageKind.category,
                slug: cat.slug,
                colorValue: cat.color,
                titlesByLang: titles,
              ),
            );
          }
        }

        Widget buildRow(int r) {
          final start = r * 3;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int c = 0; c < 3; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(
                  child: (start + c < categories.length)
                      ? Builder(
                          builder: (_) {
                            final cat = categories[start + c];
                            return CommunicatorTileCard(
                              key: Key('home_tile_${cat.slug}'),
                              tileKey: 'home_${cat.slug}',
                              slug: cat.slug,
                              label: cat.primaryName(language),
                              imagePath: cat.imagePath,
                              isPlaceholder: cat.placeholderSymbol ||
                                  (cat.imagePath?.isEmpty ?? true),
                              showOneTapDot: false,
                              categoryColorValue: cat.color,
                              highContrast: highContrast,
                              labelFontSize: spec.baseLabelFontSize,
                              minTouchTarget: spec.minTileSize,
                              touchDelayMs: touchDelayMs,
                              onActivate: () => openHomeCategory(cat),
                            );
                          },
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          );
        }

        if (canFitWithoutScroll) {
          return Column(
            key: const Key('communicator_home_grid'),
            children: [
              for (int r = 0; r < rowCount; r++) ...[
                if (r > 0) SizedBox(height: gap),
                Expanded(child: buildRow(r)),
              ],
            ],
          );
        }

        return SingleChildScrollView(
          key: const Key('communicator_home_grid'),
          child: Column(
            children: [
              for (int r = 0; r < rowCount; r++) ...[
                if (r > 0) SizedBox(height: gap),
                SizedBox(
                  height: spec.minTileSize,
                  child: buildRow(r),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildRequestsGrid({
    required List<CommunicatorCategoryTile> subtiles,
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required String? selectedKey,
    required bool highContrast,
    required int touchDelayMs,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onTapOneTapSubtile,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(tileW, isRequestsHub: true);

        return GridView.builder(
          key: const Key('communicator_requests_grid'),
          itemCount: subtiles.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final sub = subtiles[index];
            return CommunicatorTileCard(
              key: Key('requests_tile_${sub.slug}'),
              tileKey: sub.slug,
              slug: sub.slug,
              label: sub.primaryName(language),
              imagePath: sub.imagePath,
              isPlaceholder:
                  sub.placeholderSymbol || (sub.imagePath?.isEmpty ?? true),
              showOneTapDot: sub.oneTap,
              isSelected: selectedKey == sub.slug,
              categoryColorValue: sub.color,
              highContrast: highContrast,
              labelFontSize: spec.baseLabelFontSize,
              minTouchTarget: spec.minTileSize,
              touchDelayMs: touchDelayMs,
              onActivate: () {
                if (sub.oneTap) {
                  onTapOneTapSubtile(sub);
                } else {
                  final targetCat = sub.targetCategory ?? sub.slug;
                  ref.read(communicatorNavProvider.notifier).pushRoute(
                        CommunicatorRoute(
                          kind: CommunicatorPageKind.category,
                          slug: targetCat,
                          colorValue: sub.color,
                          titlesByLang: <String, String>{
                            'en': sub.en,
                            'am': sub.am,
                            'om': sub.om,
                            'ti': sub.ti,
                          },
                        ),
                      );
                }
              },
            );
          },
        );
      },
    );
  }

  Widget _buildItemGrid({
    required List<CommunicationTile> tiles,
    required int colorValue,
    required CommunicatorLayoutSpec spec,
    required String language,
    required String emptyMessage,
    required String? selectedKey,
    required bool highContrast,
    required int touchDelayMs,
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
    }) onTapTile,
  }) {
    if (tiles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: spec.baseLabelFontSize + 2,
              fontWeight: FontWeight.w600,
              color: CommunicatorPalette.mutedText(highContrast: highContrast),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeCategoryColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(tileW);

        return GridView.builder(
          key: const Key('communicator_category_grid'),
          itemCount: tiles.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final tile = tiles[index];
            return CommunicatorTileCard(
              key: Key('item_tile_${tile.tileKey}'),
              tileKey: tile.tileKey,
              slug: tile.slug,
              label: tile.displayLabel(language),
              imagePath: tile.imagePath,
              isPlaceholder: tile.placeholderSymbol ||
                  (tile.imagePath?.isEmpty ?? true),
              showOneTapDot: true,
              isSelected: selectedKey == tile.tileKey,
              categoryColorValue: colorValue,
              highContrast: highContrast,
              labelFontSize: spec.baseLabelFontSize,
              minTouchTarget: spec.minTileSize,
              touchDelayMs: touchDelayMs,
              onActivate: () => onTapTile(tile),
            );
          },
        );
      },
    );
  }

  static List<CommunicationTile> _buildBundledPhraseTiles() {
    final result = <CommunicationTile>[];
    int i = 0;
    for (final entry in kBundledSentenceAudio.entries) {
      final am = entry.key;
      final en = kBundledSentenceEn[am] ?? am;
      final om = kBundledSentenceOm[am] ?? am;
      final ti = kBundledSentenceTi[am] ?? am;
      final rel = entry.value;
      result.add(
        CommunicationTile(
          tileKey: 'phrase_$i',
          slug: 'phrase_$i',
          labelEn: en,
          labelAm: am,
          labelOm: om,
          labelTi: ti,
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
      i++;
    }
    return result;
  }
}
