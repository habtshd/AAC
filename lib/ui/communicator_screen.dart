import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/sentence_builder.dart';
import 'amharic_keyboard_dialog.dart';
import 'communicator_responsive.dart';
import 'communicator_settings_screen.dart';
import 'communicator_widgets.dart';
import 'custom_word_screen.dart';
import 'sentences_page.dart';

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

/// Active tab inside Favorites screen (`'starred'` or `'recent'`).
final favoritesTabProvider = StateProvider<String>((ref) => 'starred');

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

final communicatorCategoryTilesEditProvider =
    FutureProvider.family<List<CommunicationTile>, String>((ref, slug) {
  return ref
      .watch(tileRepositoryProvider)
      .getTilesForCategory(slug, includeHidden: true);
});

final communicatorFavoritesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref
      .watch(tileRepositoryProvider)
      .getFavoriteTiles(includeHidden: editMode);
});

final communicatorRecentTilesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref
      .watch(tileRepositoryProvider)
      .getRecentTiles(includeHidden: editMode);
});

/// Phase 4–5 response/request-oriented communicator shell:
/// 3 zones (Sentence Bar top, Grid middle, fixed Yes/No/Help bar) plus
/// caregiver edit mode, custom words, Favorites + Recent, Phrases, and Settings.
class CommunicatorScreen extends ConsumerWidget {
  const CommunicatorScreen({super.key});

  static const SentenceBuilder _sentenceBuilder = SentenceBuilder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.resolvedLanguage;
    final hc = settings.highContrast;
    final editMode = settings.editMode;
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

    void invalidateTileProviders() {
      ref.invalidate(communicatorCategoryTilesProvider);
      ref.invalidate(communicatorCategoryTilesEditProvider);
      ref.invalidate(communicatorFavoritesProvider);
      ref.invalidate(communicatorRecentTilesProvider);
      ref.invalidate(allItemsProvider);
    }

    String defaultAddCategoryForRoute(CommunicatorRoute route) {
      if (route.kind == CommunicatorPageKind.phrases) return 'phrases';
      if (route.kind == CommunicatorPageKind.favorites) return 'favorites';
      if (route.kind == CommunicatorPageKind.category) {
        for (final c in kCustomWordCategories) {
          if (c.slug == route.slug) return c.slug;
        }
      }
      return 'responses';
    }

    Future<void> openAddCustomWord(String initialCategory) async {
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CustomWordFormScreen(
            initialCategory: initialCategory,
          ),
        ),
      );
      if (changed == true) {
        invalidateTileProviders();
      }
    }

    Future<void> openTileEditActions(
      CommunicationTile tile,
      List<CommunicationTile> categoryTiles,
      String? activeCategorySlug,
    ) async {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tile.displayLabel(lang),
                  style: const TextStyle(
                    fontFamily: 'Menbere',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const Key('edit_action_star'),
                  onPressed: () => Navigator.pop(ctx, 'star'),
                  child: Text(
                    tile.isFavorite ? 'Unstar Favorite' : 'Star as Favorite',
                    style: const TextStyle(fontFamily: 'Menbere'),
                  ),
                ),
                OutlinedButton(
                  key: const Key('edit_action_hide'),
                  onPressed: () => Navigator.pop(ctx, 'hide'),
                  child: Text(
                    tile.isHidden ? 'Show Tile' : 'Hide Tile',
                    style: const TextStyle(fontFamily: 'Menbere'),
                  ),
                ),
                if (activeCategorySlug != null &&
                    categoryTiles.indexWhere((t) => t.tileKey == tile.tileKey) > 0)
                  OutlinedButton(
                    key: const Key('edit_action_move_earlier'),
                    onPressed: () => Navigator.pop(ctx, 'move_earlier'),
                    child: const Text(
                      'Move Earlier',
                      style: TextStyle(fontFamily: 'Menbere'),
                    ),
                  ),
                if (activeCategorySlug != null &&
                    categoryTiles.indexWhere((t) => t.tileKey == tile.tileKey) <
                        categoryTiles.length - 1)
                  OutlinedButton(
                    key: const Key('edit_action_move_later'),
                    onPressed: () => Navigator.pop(ctx, 'move_later'),
                    child: const Text(
                      'Move Later',
                      style: TextStyle(fontFamily: 'Menbere'),
                    ),
                  ),
                if (tile.isCustom) ...[
                  OutlinedButton(
                    key: const Key('edit_action_edit_custom'),
                    onPressed: () => Navigator.pop(ctx, 'edit'),
                    child: const Text(
                      'Edit Custom Word',
                      style: TextStyle(fontFamily: 'Menbere'),
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('edit_action_delete_custom'),
                    onPressed: () => Navigator.pop(ctx, 'delete'),
                    child: const Text(
                      'Delete Custom Word',
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        color: Color(0xFFC62828),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(fontFamily: 'Menbere')),
                ),
              ],
            ),
          ),
        ),
      );

      if (action == null || !context.mounted) return;
      final tileRepo = ref.read(tileRepositoryProvider);

      switch (action) {
        case 'star':
          await tileRepo.toggleFavorite(tile.tileKey);
          invalidateTileProviders();
          break;
        case 'hide':
          await tileRepo.setTileHidden(
            tile.tileKey,
            !tile.isHidden,
            categorySlug: tile.communicatorCategory,
          );
          invalidateTileProviders();
          break;
        case 'move_earlier':
        case 'move_later':
          final list = categoryTiles.map((e) => e.tileKey).toList();
          final idx = list.indexOf(tile.tileKey);
          final target = action == 'move_earlier' ? idx - 1 : idx + 1;
          if (idx >= 0 && target >= 0 && target < list.length) {
            final moved = list.removeAt(idx);
            list.insert(target, moved);
            if (currentRoute.kind == CommunicatorPageKind.favorites) {
              await tileRepo.setFavoriteOrder(list);
            } else if (activeCategorySlug != null) {
              await tileRepo.reorderCategoryTiles(activeCategorySlug, list);
            }
            invalidateTileProviders();
          }
          break;
        case 'edit':
          final changed = await Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => CustomWordFormScreen(existingTile: tile),
            ),
          );
          if (changed == true) invalidateTileProviders();
          break;
        case 'delete':
          final confirm = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text(
                'Delete Custom Word?',
                style: TextStyle(fontFamily: 'Menbere'),
              ),
              content: Text(
                'Delete "${tile.displayLabel(lang)}" and its custom image/audio recordings?',
                style: const TextStyle(fontFamily: 'Menbere'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel', style: TextStyle(fontFamily: 'Menbere')),
                ),
                FilledButton(
                  key: const Key('confirm_delete_custom_word'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete', style: TextStyle(fontFamily: 'Menbere')),
                ),
              ],
            ),
          );
          if (confirm == true && tile.customId != null) {
            await tileRepo.deleteCustomWord(tile.customId!);
            invalidateTileProviders();
          }
          break;
      }
    }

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
                if (context.mounted) {
                  ref.invalidate(communicatorRecentTilesProvider);
                }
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

              Future<void> handleOpenKeyboard() async {
                final typed = await showEthiopicKeyboardModal(
                  context,
                  initialText: ref.read(communicatorSentenceProvider).text,
                  highContrast: hc,
                );
                if (typed == null || typed.trim().isEmpty || !context.mounted) {
                  return;
                }
                final clean = typed.trim();
                final built = BuiltSentence(
                  language: lang,
                  text: clean,
                  templateType: 'response',
                );
                ref.read(communicatorSentenceProvider.notifier).setSentence(
                      text: clean,
                      builtSentence: built,
                      activeTile: null,
                      selectedKey: null,
                    );
                await ref.read(communicatorSpeechServiceProvider).speakSentence(built);
              }

              Future<void> handleOpenSettings() async {
                final currentPin = ref.read(editPinProvider);
                if (currentPin != null && currentPin.isNotEmpty) {
                  final entered = await showCommunicatorPinDialog(
                    context,
                    strings: strings,
                  );
                  if (!context.mounted || entered == null) return;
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
                    builder: (_) => const CommunicatorSettingsScreen(),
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
                editMode: editMode,
                touchDelayMs: settings.touchDelayMs,
                onTapTile: (tile, {String? selectedKeyOverride}) async {
                  if (editMode) {
                    final catSlug =
                        currentRoute.kind == CommunicatorPageKind.category
                            ? currentRoute.slug
                            : (currentRoute.kind == CommunicatorPageKind.favorites
                                ? 'favorites'
                                : tile.communicatorCategory);
                    final catList = currentRoute.kind ==
                            CommunicatorPageKind.favorites
                        ? (ref.read(communicatorFavoritesProvider).valueOrNull ??
                            <CommunicationTile>[tile])
                        : (ref
                                .read(communicatorCategoryTilesEditProvider(catSlug))
                                .valueOrNull ??
                            <CommunicationTile>[tile]);
                    await openTileEditActions(tile, catList, catSlug);
                    return;
                  }
                  await handleSpeakTile(
                    tile,
                    selectedKeyOverride: selectedKeyOverride,
                  );
                },
                onTapOneTapSubtile: handleOneTapSubtile,
                onInvalidate: invalidateTileProviders,
              );

              final header = CommunicatorSentenceBar(
                spec: spec,
                strings: strings,
                sentenceText: sentenceState.text,
                canPop: canPop,
                isSpeaking: isSpeaking,
                highContrast: hc,
                screenTitle: canPop ? currentRoute.titleFor(lang) : null,
                showKeyboardButton: settings.showAmharicKeyboard,
                onOpenKeyboard: handleOpenKeyboard,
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

              Widget? editBanner;
              if (editMode) {
                editBanner = Container(
                  key: const Key('communicator_edit_mode_bar'),
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: hc
                        ? const Color(0xFF1F2937)
                        : const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hc ? Colors.white54 : const Color(0xFF6A1B9A),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Caregiver Edit Mode: tap any tile to star, hide, reorder, or edit.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: CommunicatorPalette.primaryText(
                                highContrast: hc),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: const Key('edit_bar_add_word'),
                        onPressed: () => openAddCustomWord(
                          defaultAddCategoryForRoute(currentRoute),
                        ),
                        child: Text(
                          '+ Add Word',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            color: CommunicatorPalette.primaryText(
                                highContrast: hc),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        key: const Key('edit_bar_done'),
                        onPressed: () => ref
                            .read(settingsProvider.notifier)
                            .setEditMode(false),
                        child: Text(
                          'Done',
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontWeight: FontWeight.w700,
                            color: CommunicatorPalette.primaryText(
                                highContrast: hc),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              Widget? predictionStrip;
              if (settings.showPredictionStrip && !editMode) {
                final predicted = ref.watch(predictedItemsProvider);
                if (predicted.isNotEmpty) {
                  predictionStrip = SizedBox(
                    key: const Key('communicator_prediction_strip'),
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: predicted.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final pItem = predicted[i];
                        return OutlinedButton(
                          onPressed: () async {
                            final slug = pItem.slug;
                            if (slug != null && slug.isNotEmpty) {
                              final tile = await ref
                                  .read(tileRepositoryProvider)
                                  .getTileBySlug(slug);
                              if (tile != null) {
                                await handleSpeakTile(tile);
                                return;
                              }
                            }
                            final fallbackText = pItem.primaryLabel(lang);
                            ref
                                .read(communicatorSentenceProvider.notifier)
                                .setSentence(
                                  text: fallbackText,
                                  builtSentence: BuiltSentence(
                                    language: lang,
                                    text: fallbackText,
                                    templateType: 'response',
                                  ),
                                );
                            await ref.read(audioServiceProvider).speak([pItem]);
                          },
                          child: Text(
                            pItem.primaryLabel(lang),
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontWeight: FontWeight.w700,
                              color: CommunicatorPalette.primaryText(
                                  highContrast: hc),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }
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
                              if (editBanner != null) editBanner,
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
                              if (editBanner != null) ...[
                                const SizedBox(height: 6),
                                editBanner,
                              ],
                              if (predictionStrip != null) ...[
                                const SizedBox(height: 6),
                                predictionStrip,
                              ],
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
    required bool editMode,
    required int touchDelayMs,
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
    }) onTapTile,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onTapOneTapSubtile,
    required VoidCallback onInvalidate,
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
        final tilesAsync = ref.watch(
          editMode
              ? communicatorCategoryTilesEditProvider(route.slug)
              : communicatorCategoryTilesProvider(route.slug),
        );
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
            editMode: editMode,
            touchDelayMs: touchDelayMs,
            onTapTile: onTapTile,
          ),
        );

      case CommunicatorPageKind.favorites:
        final activeTab = ref.watch(favoritesTabProvider);
        final favAsync = ref.watch(communicatorFavoritesProvider);
        final recentAsync = ref.watch(communicatorRecentTilesProvider);

        return Column(
          key: const Key('favorites_screen_view'),
          children: [
            Row(
              children: [
                ChoiceChip(
                  key: const Key('favorites_tab_starred'),
                  showCheckmark: false,
                  selected: activeTab == 'starred',
                  selectedColor: highContrast
                      ? Colors.white
                      : Color(CommunicatorPalette.neutralColor),
                  label: Text(
                    'Favorites',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontWeight: FontWeight.w700,
                      color: activeTab == 'starred'
                          ? (highContrast ? Colors.black : Colors.white)
                          : CommunicatorPalette.primaryText(
                              highContrast: highContrast),
                    ),
                  ),
                  onSelected: (_) =>
                      ref.read(favoritesTabProvider.notifier).state = 'starred',
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  key: const Key('favorites_tab_recent'),
                  showCheckmark: false,
                  selected: activeTab == 'recent',
                  selectedColor: highContrast
                      ? Colors.white
                      : Color(CommunicatorPalette.neutralColor),
                  label: Text(
                    'Recent',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      fontWeight: FontWeight.w700,
                      color: activeTab == 'recent'
                          ? (highContrast ? Colors.black : Colors.white)
                          : CommunicatorPalette.primaryText(
                              highContrast: highContrast),
                    ),
                  ),
                  onSelected: (_) =>
                      ref.read(favoritesTabProvider.notifier).state = 'recent',
                ),
                const Spacer(),
                if (activeTab == 'recent' && editMode)
                  OutlinedButton(
                    key: const Key('favorites_clear_recent_btn'),
                    onPressed: () async {
                      await ref.read(tileRepositoryProvider).clearRecents();
                      onInvalidate();
                    },
                    child: Text(
                      'Clear Recent',
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        color: CommunicatorPalette.primaryText(
                            highContrast: highContrast),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: spec.gridSpacing),
            Expanded(
              child: (activeTab == 'recent' ? recentAsync : favAsync).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('$err')),
                data: (tiles) => _buildItemGrid(
                  tiles: tiles,
                  colorValue: CommunicatorPalette.neutralColor,
                  spec: spec,
                  language: language,
                  emptyMessage: activeTab == 'recent'
                      ? 'No recently spoken words yet.'
                      : strings.emptyFavorites,
                  selectedKey: selectedKey,
                  highContrast: highContrast,
                  editMode: editMode,
                  touchDelayMs: touchDelayMs,
                  onTapTile: onTapTile,
                ),
              ),
            ),
          ],
        );

      case CommunicatorPageKind.phrases:
        final customPhrases = ref
                .watch(
                  editMode
                      ? communicatorCategoryTilesEditProvider('phrases')
                      : communicatorCategoryTilesProvider('phrases'),
                )
                .valueOrNull ??
            const <CommunicationTile>[];
        return PhrasesCategoryView(
          spec: spec,
          language: language,
          highContrast: highContrast,
          editMode: editMode,
          touchDelayMs: touchDelayMs,
          selectedKey: selectedKey,
          customPhraseTiles: customPhrases,
          onTapTile: (tile) => onTapTile(tile),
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
    required bool editMode,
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
            final needsTranslation = tile.isCustom && tile.needsTranslation(language);
            final noRecording = tile.isCustom && !tile.hasRecordingFor(language);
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
              editMode: editMode,
              needsTranslationBadge: editMode && needsTranslation,
              noRecordingBadge: editMode && noRecording,
              isHiddenTile: tile.isHidden,
              isFavoriteTile: tile.isFavorite,
              onActivate: () => onTapTile(tile),
            );
          },
        );
      },
    );
  }
}
