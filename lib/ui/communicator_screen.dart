import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../data/tile_repository.dart';
import '../providers.dart';
import '../services/sentence_builder.dart';
import 'amharic_keyboard_dialog.dart';
import 'caregiver_dashboard_screen.dart';
import 'category_management_screen.dart';
import 'communicator_responsive.dart';
import 'communicator_settings_screen.dart';
import 'communicator_widgets.dart';
import 'custom_word_screen.dart';
import 'quick_add_dialogs.dart';
import 'sentences_page.dart';
import 'shared_library_dialog.dart';
import 'symbol_widget.dart';

enum CommunicatorPageKind {
  home,
  intentionDirect,
  requestSubHubs,
  intentionCategories,
  intentionItems,
  hubSubCategories,
  words,
  sentenceHub,
  requests,
  category,
  phrases,
  favorites,
  search,
  folderItems,
}

@immutable
class CommunicatorRoute {
  const CommunicatorRoute({
    required this.kind,
    required this.slug,
    required this.colorValue,
    this.subCategorySlug,
    this.intention,
    this.requestMode,
    this.folderId,
    this.titlesByLang = const <String, String>{},
  });

  const CommunicatorRoute.home()
      : kind = CommunicatorPageKind.home,
        slug = 'home',
        colorValue = CommunicatorPalette.neutralColor,
        subCategorySlug = null,
        intention = null,
        requestMode = null,
        folderId = null,
        titlesByLang = const <String, String>{};

  final CommunicatorPageKind kind;
  final String slug;
  final int colorValue;
  final String? subCategorySlug;
  final CommunicationIntention? intention;
  final String? requestMode;
  final int? folderId;
  final Map<String, String> titlesByLang;

  String titleFor(String language) =>
      titlesByLang[language] ??
      titlesByLang['en'] ??
      titlesByLang['am'] ??
      slug;
}

class _MainHubDestination {
  const _MainHubDestination({
    required this.slug,
    required this.kind,
    required this.am,
    required this.en,
    required this.om,
    required this.ti,
    required this.symbolPath,
    required this.colorValue,
    this.intention,
  });

  final String slug;
  final CommunicatorPageKind kind;
  final String am;
  final String en;
  final String om;
  final String ti;
  final String symbolPath;
  final int colorValue;
  final CommunicationIntention? intention;

  Map<String, String> get titlesByLang => <String, String>{
        'am': am,
        'en': en,
        'om': om,
        'ti': ti,
      };

  String labelFor(String language) => switch (language) {
        'en' => en,
        'om' => om,
        'ti' => ti,
        _ => am,
      };
}

const List<_MainHubDestination> _mainHubDestinations = <_MainHubDestination>[
  _MainHubDestination(
    slug: 'greeting',
    kind: CommunicatorPageKind.intentionDirect,
    am: 'ሰላምታ',
    en: 'Greeting',
    om: 'Nagaa',
    ti: 'ሰላምታ',
    symbolPath: 'symbols/hello.png',
    colorValue: CommunicatorPalette.responsesColor,
    intention: CommunicationIntention.greeting,
  ),
  _MainHubDestination(
    slug: 'response',
    kind: CommunicatorPageKind.intentionDirect,
    am: 'መልስ',
    en: 'Response',
    om: 'Deebii',
    ti: 'መልሲ',
    symbolPath: 'symbols/yes.png',
    colorValue: CommunicatorPalette.actionsColor,
    intention: CommunicationIntention.response,
  ),
  _MainHubDestination(
    slug: 'request',
    kind: CommunicatorPageKind.requestSubHubs,
    am: 'ፍላጎት',
    en: 'Request',
    om: 'Gaaffii Fedhii',
    ti: 'ድሌት',
    symbolPath: 'symbols/please.png',
    colorValue: CommunicatorPalette.requestsColor,
    intention: CommunicationIntention.request,
  ),
  _MainHubDestination(
    slug: 'pain',
    kind: CommunicatorPageKind.intentionItems,
    am: 'ህመም',
    en: 'Pain',
    om: 'Dhukkubbii',
    ti: 'ቃንዛ',
    symbolPath: 'symbols/pain.png',
    colorValue: 0xFFC62828,
    intention: CommunicationIntention.request,
  ),
  _MainHubDestination(
    slug: 'feelings',
    kind: CommunicatorPageKind.intentionItems,
    am: 'ስሜቶች',
    en: 'Feelings',
    om: 'Miira',
    ti: 'ስምዒታት',
    symbolPath: 'symbols/happy.png',
    colorValue: 0xFFF9A825,
    intention: CommunicationIntention.request,
  ),
  _MainHubDestination(
    slug: 'question',
    kind: CommunicatorPageKind.intentionCategories,
    am: 'ጥያቄ',
    en: 'Question',
    om: 'Gaaffii',
    ti: 'ሕቶ',
    symbolPath: 'symbols/what.png',
    colorValue: CommunicatorPalette.placesColor,
    intention: CommunicationIntention.question,
  ),
  _MainHubDestination(
    slug: 'preference',
    kind: CommunicatorPageKind.intentionCategories,
    am: 'ምርጫ',
    en: 'Preference',
    om: 'Filannoo',
    ti: 'ምርጫ',
    symbolPath: 'symbols/like.png',
    colorValue: CommunicatorPalette.peopleColor,
    intention: CommunicationIntention.preference,
  ),
  _MainHubDestination(
    slug: 'words',
    kind: CommunicatorPageKind.hubSubCategories,
    am: 'ቃላት',
    en: 'Words',
    om: 'Jechoota',
    ti: 'ቃላት',
    symbolPath: 'symbols/all_core.png',
    colorValue: 0xFF37474F,
  ),
  _MainHubDestination(
    slug: 'favorites',
    kind: CommunicatorPageKind.favorites,
    am: 'ተወዳጆች',
    en: 'Favorites',
    om: 'Jaallatamoo',
    ti: 'ዝተፈተዉ',
    symbolPath: 'symbols/happy.png',
    colorValue: CommunicatorPalette.thingsColor,
  ),
  _MainHubDestination(
    slug: 'my_custom_tiles',
    kind: CommunicatorPageKind.category,
    am: 'የእኔ ካርዶች',
    en: 'My Tiles',
    om: 'Kaardii Koo',
    ti: 'ናተይ ካርድታት',
    symbolPath: 'symbols/all_core.png',
    colorValue: CommunicatorPalette.neutralColor,
  ),
  _MainHubDestination(
    slug: 'shared_library',
    kind: CommunicatorPageKind.category,
    am: 'የጋራ ላይብረሪ',
    en: 'Library',
    om: 'Kuusaa Waliinii',
    ti: 'ናይ ሓባር ላይብረሪ',
    symbolPath: 'symbols/book.png',
    colorValue: CommunicatorPalette.placesColor,
  ),
];

String _categorySymbolPath(String slug) => switch (slug) {
      'feelings' => 'symbols/happy.png',
      'food' => 'symbols/injera.png',
      'people' => 'symbols/mom.png',
      'animals' => 'symbols/dog.png',
      'objects' => 'symbols/bag.png',
      'places' => 'symbols/house.png',
      'body' => 'symbols/hand.png',
      _ => 'symbols/all_core.png',
    };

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

  void setStack(List<CommunicatorRoute> routes) {
    state = routes.isEmpty
        ? const <CommunicatorRoute>[CommunicatorRoute.home()]
        : List<CommunicatorRoute>.unmodifiable(routes);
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

  void clearSelectedKey() {
    if (state.selectedKey == null) return;
    state = CommunicatorSentenceState(
      text: state.text,
      builtSentence: state.builtSentence,
      activeTile: state.activeTile,
      selectedKey: null,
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

/// Controls the in-page Search overlay opened from the bottom menu.
final inlineSearchOpenProvider = StateProvider<bool>((ref) => false);

/// Controls the drop-up Quick Words (Yes / No / Help) panel above the bottom menu.
final quickWordsMenuOpenProvider = StateProvider<bool>((ref) => false);

/// The tile the user last tapped. Used to offer "Record" when it has no sound.
final lastSpokenTileProvider = StateProvider<CommunicationTile?>((ref) => null);

/// Set when the user asks to record sound for a tile; the board opens its editor.
final recordSoundRequestProvider =
    StateProvider<CommunicationTile?>((ref) => null);

final movingTileProvider = StateProvider<
    ({
      CommunicationTile tile,
      String categorySlug,
      List<String> orderedKeys,
    })?>((ref) => null);

final _activeGridKeysProvider = StateProvider<List<String>>((ref) => const []);

final communicatorHomeCategoriesProvider =
    FutureProvider<List<CommunicatorCategoryTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getHomeCategories();
});

final communicatorTileOverridesProvider =
    FutureProvider<Map<String, TileOverride>>((ref) {
  ref.watch(tileDataVersionProvider);
  return ref.watch(tileRepositoryProvider).getTileOverrides();
});

final communicatorWordsCategoriesProvider =
    FutureProvider<List<CommunicatorCategoryTile>>((ref) {
  return ref.watch(tileRepositoryProvider).getWordsCategories();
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
  ref.watch(tileDataVersionProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref
      .watch(tileRepositoryProvider)
      .getFavoriteTiles(includeHidden: editMode);
});

final communicatorFavoriteRecordsProvider =
    FutureProvider<Map<String, FavoriteRecord>>((ref) async {
  ref.watch(tileDataVersionProvider);
  final records = await ref.watch(tileRepositoryProvider).getFavoriteRecords();
  return <String, FavoriteRecord>{
    for (final r in records) r.tileKey: r,
  };
});

final communicatorRecentTilesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  ref.watch(tileDataVersionProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref
      .watch(tileRepositoryProvider)
      .getRecentTiles(includeHidden: editMode);
});

final communicatorSearchTilesProvider =
    FutureProvider<List<CommunicationTile>>((ref) {
  ref.watch(tileDataVersionProvider);
  return ref.watch(tileRepositoryProvider).getSearchableTiles();
});

final communicatorHubSentenceTilesProvider = FutureProvider.family<
    List<CommunicationTile>,
    ({String hubSlug, String subSlug, bool includeHidden})>((ref, args) {
  return ref.watch(tileRepositoryProvider).getBundledPhraseTiles(
        topic: args.hubSlug,
        subTopic: args.subSlug,
        includeHidden: args.includeHidden,
      );
});

final communicatorWordSubCategoryTilesProvider = FutureProvider.family<
    List<CommunicationTile>,
    ({String subSlug, bool includeHidden})>((ref, args) {
  return ref.watch(tileRepositoryProvider).getWordTilesForSubCategory(
        args.subSlug,
        includeHidden: args.includeHidden,
      );
});

final communicatorFavoriteSubCategoryTilesProvider = FutureProvider.family<
    List<CommunicationTile>,
    ({String subSlug, bool includeHidden})>((ref, args) {
  return ref.watch(tileRepositoryProvider).getFavoriteTilesForSubCategory(
        args.subSlug,
        includeHidden: args.includeHidden,
      );
});

/// Phase 4–5 response/request-oriented communicator shell:
/// 3 zones (Sentence Bar top, Grid middle, fixed Yes/No/Help bar) plus
/// caregiver edit mode, custom words, Favorites + Recent, Phrases, and Settings.
double _effectiveTileFontSize(double base, int? textSizeOverride) {
  if (textSizeOverride == null) return base;
  return base + (textSizeOverride.clamp(0, 2) - 1) * 3.0;
}

class CommunicatorScreen extends ConsumerWidget {
  const CommunicatorScreen({super.key});

  static CommunicationIntention _inferIntentionForTile(CommunicationTile tile) {
    if (tile.slug.startsWith('greetings.')) {
      return CommunicationIntention.greeting;
    }
    if (tile.templateType == 'response' ||
        tile.communicatorCategory == 'responses') {
      return CommunicationIntention.response;
    }
    return CommunicationIntention.request;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final lang = settings.resolvedLanguage;
    final hc = settings.highContrast;
    final editMode = settings.editMode;
    final strings = CommunicatorStrings(kUiLanguage);

    final navStack = ref.watch(communicatorNavProvider);
    final currentRoute =
        navStack.isNotEmpty ? navStack.last : const CommunicatorRoute.home();
    final canPop = navStack.length > 1;
    final inlineSearchOpen = ref.watch(inlineSearchOpenProvider);
    final quickWordsOpen = ref.watch(quickWordsMenuOpenProvider);

    final sentenceState = ref.watch(communicatorSentenceProvider);
    final engineState = ref.watch(communicationEngineProvider);
    final engine = ref.read(communicationEngineProvider.notifier);
    final isSpeaking = ref.watch(isSpeakingProvider);

    ref.listen<AsyncValue<String?>>(audioFeedbackProvider, (_, next) {
      final message = next.valueOrNull;
      if (message == null || !context.mounted) return;
      final noSoundTile = ref.read(lastSpokenTileProvider);
      final isAmLang = kUiLanguage == 'am';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            action: noSoundTile == null
                ? null
                : SnackBarAction(
                    label: isAmLang ? 'ቅዳ' : 'Record',
                    onPressed: () => ref
                        .read(recordSoundRequestProvider.notifier)
                        .state = noSoundTile,
                  ),
          ),
        );
    });

    final mediaQuery = MediaQuery.of(context);
    final textScale = mediaQuery.textScaler.scale(1.0);
    final fixedBarAsync = ref.watch(communicatorFixedBarTilesProvider);
    final searchTilesAsync = ref.watch(communicatorSearchTilesProvider);
    final searchTiles =
        searchTilesAsync.valueOrNull ?? const <CommunicationTile>[];

    void invalidateTileProviders() {
      ref.read(tileDataVersionProvider.notifier).state++;
      ref.invalidate(communicatorHomeCategoriesProvider);
      ref.invalidate(communicatorWordsCategoriesProvider);
      ref.invalidate(communicatorRequestsSubtilesProvider);
      ref.invalidate(communicatorFixedBarTilesProvider);
      ref.invalidate(communicatorBundledPhrasesProvider);
      ref.invalidate(communicatorCategoryTilesProvider);
      ref.invalidate(communicatorCategoryTilesEditProvider);
      ref.invalidate(communicatorFavoritesProvider);
      ref.invalidate(communicatorTileOverridesProvider);
      ref.invalidate(communicatorTilePrefsProvider);
      ref.invalidate(communicatorFavoriteRecordsProvider);
      ref.invalidate(communicatorRecentTilesProvider);
      ref.invalidate(communicatorSearchTilesProvider);
      ref.invalidate(communicatorHubSentenceTilesProvider);
      ref.invalidate(communicatorWordSubCategoryTilesProvider);
      ref.invalidate(communicatorFavoriteSubCategoryTilesProvider);
      ref.invalidate(communicatorCustomTilesProvider);
      ref.invalidate(communicatorCoreHomeTilesProvider);
      ref.invalidate(communicationFoldersProvider);
      ref.invalidate(giveMeCategoriesProvider);
      ref.invalidate(giveMeCategoryTilesProvider);
      ref.invalidate(allItemsProvider);
    }

    String defaultAddCategoryForRoute(CommunicatorRoute route) {
      if (route.kind == CommunicatorPageKind.phrases ||
          route.kind == CommunicatorPageKind.sentenceHub) {
        return 'phrases';
      }
      if (route.kind == CommunicatorPageKind.intentionDirect) {
        return route.intention == CommunicationIntention.greeting
            ? 'phrases'
            : 'responses';
      }
      if (route.kind == CommunicatorPageKind.intentionItems) {
        return switch (route.slug) {
          'food' => 'requests_food',
          'animals' => 'requests_animals',
          'objects' => 'requests_objects',
          'body' => 'requests_pain',
          'pain' => 'requests_pain',
          'feelings' => 'feelings',
          'people' => 'people',
          'places' => 'places',
          _ => 'responses',
        };
      }
      if (route.kind == CommunicatorPageKind.favorites) return 'favorites';
      if (route.kind == CommunicatorPageKind.words) return 'responses';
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
      String? activeCategorySlug, {
      bool allowHide = true,
    }) async {
      final tileIdx =
          categoryTiles.indexWhere((t) => t.tileKey == tile.tileKey);
      final canMoveEarlier = activeCategorySlug != null && tileIdx > 0;
      final canMoveLater = activeCategorySlug != null &&
          tileIdx >= 0 &&
          tileIdx < categoryTiles.length - 1;
      final action = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 420),
        builder: (ctx) => _TileEditActionSheet(
          label: tile.displayLabel(lang),
          tile: tile,
          allowHide: allowHide,
          canMoveEarlier: canMoveEarlier,
          canMoveLater: canMoveLater,
          highContrast: hc,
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
        case 'reset':
          await tileRepo.resetTileOverride(tile.tileKey);
          invalidateTileProviders();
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
                  child: const Text('Cancel',
                      style: TextStyle(fontFamily: 'Menbere')),
                ),
                FilledButton(
                  key: const Key('confirm_delete_custom_word'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete',
                      style: TextStyle(fontFamily: 'Menbere')),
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

    Future<void> openCategoryFolderEditor(
      CommunicatorCategoryTile cat, {
      required String overridePrefix,
    }) async {
      final folderTile = CommunicationTile(
        tileKey: '$overridePrefix:${cat.slug}',
        slug: cat.slug,
        labelEn: cat.en,
        labelAm: cat.am,
        labelOm: cat.om,
        labelTi: cat.ti,
        imagePath: cat.imagePath,
        placeholderSymbol: cat.placeholderSymbol,
        communicatorCategory: 'responses',
        templateType: 'response',
        hasOverride: cat.hasOverride,
      );
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CustomWordFormScreen(
            existingTile: folderTile,
            isCategoryFolder: true,
          ),
        ),
      );
      if (changed == true) {
        invalidateTileProviders();
      }
    }

    Future<void> openRequestsSubtileEdit(CommunicatorCategoryTile sub) async {
      if (sub.oneTap && (sub.targetTileSlug?.isNotEmpty ?? false)) {
        final repo = ref.read(tileRepositoryProvider);
        final targetTile = await repo.getTileBySlug(sub.targetTileSlug!) ??
            await repo.getTileByKey(sub.targetTileSlug!);
        if (targetTile != null && context.mounted) {
          await openTileEditActions(
            targetTile,
            const <CommunicationTile>[],
            null,
            allowHide: false,
          );
          return;
        }
      }
      if (context.mounted) {
        await openCategoryFolderEditor(sub, overridePrefix: 'req_sub');
      }
    }

    return PopScope(
      canPop: !canPop && !inlineSearchOpen && !quickWordsOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (quickWordsOpen) {
          ref.read(quickWordsMenuOpenProvider.notifier).state = false;
        } else if (inlineSearchOpen) {
          ref.read(inlineSearchOpenProvider.notifier).state = false;
        } else if (canPop) {
          ref.read(communicatorNavProvider.notifier).popRoute();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: hc ? Brightness.light : Brightness.dark,
          statusBarBrightness: hc ? Brightness.dark : Brightness.light,
          systemNavigationBarColor:
              CommunicatorPalette.scaffoldBackground(highContrast: hc),
          systemNavigationBarIconBrightness:
              hc ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: true,
        ),
        child: Scaffold(
          backgroundColor:
              CommunicatorPalette.scaffoldBackground(highContrast: hc),
          body: SafeArea(
            top: true,
            bottom: true,
            left: true,
            right: true,
            minimum: EdgeInsets.zero,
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
                final isMobile = !spec.isTablet;

                final fixedTiles =
                    fixedBarAsync.valueOrNull ?? const <CommunicationTile>[];
                final yesTile = fixedTiles.isNotEmpty ? fixedTiles[0] : null;
                final noTile = fixedTiles.length > 1 ? fixedTiles[1] : null;
                final helpTile = fixedTiles.length > 2 ? fixedTiles[2] : null;

                Future<void> handleSpeakTile(
                  CommunicationTile tile, {
                  String? selectedKeyOverride,
                  CommunicationIntention? intentionOverride,
                  String? requestModeOverride,
                }) async {
                  ref.read(lastSpokenTileProvider.notifier).state = tile;
                  if (currentRoute.slug.startsWith('word_sub:')) {
                    // Words hub: speak and show only the word, e.g. "Water".
                    final word = tile.displayLabel(lang);
                    ref.read(communicatorSentenceProvider.notifier).setSentence(
                          text: word,
                          builtSentence: BuiltSentence(
                            language: lang,
                            text: word,
                            templateType: 'response',
                          ),
                          activeTile: tile,
                          selectedKey: selectedKeyOverride ?? tile.tileKey,
                        );
                    unawaited(
                      ref
                          .read(communicatorSpeechServiceProvider)
                          .speakWordOnly(tile, languageOverride: lang),
                    );
                    ref.invalidate(communicatorRecentTilesProvider);
                    return;
                  }
                  final targetIntention = intentionOverride ??
                      currentRoute.intention ??
                      _inferIntentionForTile(tile);
                  final resolved = await engine.selectTile(
                    tile,
                    intentionOverride: targetIntention,
                    requestMode:
                        requestModeOverride ?? currentRoute.requestMode,
                    speakOnSelect: false,
                    replaceExisting: true,
                  );
                  if (!context.mounted) return;
                  if (!resolved.isAvailable) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text(strings.unavailableExpression)),
                      );
                  } else {
                    ref.read(communicatorSentenceProvider.notifier).setSentence(
                          text:
                              ref.read(communicationEngineProvider).displayText,
                          builtSentence: resolved.sentence,
                          activeTile: tile,
                          selectedKey: selectedKeyOverride ?? tile.tileKey,
                        );
                    unawaited(
                      ref
                          .read(communicatorSpeechServiceProvider)
                          .speakResolvedExpression(resolved),
                    );
                  }
                  ref.invalidate(communicatorRecentTilesProvider);
                }

                Future<void> handleToggleFavorite(
                  CommunicationTile tile, {
                  CommunicationIntention? intentionOverride,
                }) async {
                  final defaultIntent = intentionOverride ??
                      currentRoute.intention ??
                      _inferIntentionForTile(tile);
                  await ref.read(tileRepositoryProvider).toggleFavorite(
                        tile.tileKey,
                        defaultIntention: defaultIntent,
                      );
                  invalidateTileProviders();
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
                    await handleSpeakTile(
                      tile,
                      selectedKeyOverride: sub.slug,
                      intentionOverride: CommunicationIntention.request,
                    );
                  }
                }

                Future<void> handleSpeakSentenceBar() async {
                  if (!engineState.isEmpty) {
                    await engine.speakMessage();
                    return;
                  }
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

                void handleDeleteLastSentenceBar() {
                  engine.deleteLast();
                  final remaining = ref.read(communicationEngineProvider);
                  if (remaining.isEmpty) {
                    ref.read(communicatorSentenceProvider.notifier).clear();
                  } else {
                    final last = remaining.tokens.last;
                    ref.read(communicatorSentenceProvider.notifier).setSentence(
                          text: remaining.displayText,
                          builtSentence: last.resolved.sentence,
                          activeTile: last.tile,
                          selectedKey: last.tile.tileKey,
                        );
                  }
                }

                void handleClearSentenceBar() {
                  engine.clear();
                  ref.read(communicatorSentenceProvider.notifier).clear();
                }

                Future<void> handleOpenKeyboard() async {
                  final typed = await showEthiopicKeyboardModal(
                    context,
                    initialText: ref.read(communicatorSentenceProvider).text,
                    highContrast: hc,
                  );
                  if (typed == null ||
                      typed.trim().isEmpty ||
                      !context.mounted) {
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
                  await ref
                      .read(communicatorSpeechServiceProvider)
                      .speakSentence(built);
                }

                Future<void> handleQuickAdd() async {
                  final repo = ref.read(repositoryProvider);
                  final registry = ref.read(assetRegistryProvider);
                  bool? saved;

                  switch (currentRoute.kind) {
                    case CommunicatorPageKind.home:
                    case CommunicatorPageKind.favorites:
                      saved = await showQuickAddFolderDialog(
                        context,
                        repository: repo,
                        registry: registry,
                        language: lang,
                        highContrast: hc,
                      );
                      break;
                    case CommunicatorPageKind.requestSubHubs:
                    case CommunicatorPageKind.intentionCategories:
                      saved = await showQuickAddCategoryDialog(
                        context,
                        repository: repo,
                        registry: registry,
                        intention: currentRoute.intention ??
                            CommunicationIntention.request,
                        language: lang,
                        highContrast: hc,
                      );
                      break;
                    default:
                      final catSlug = currentRoute.kind ==
                              CommunicatorPageKind.intentionItems
                          ? (currentRoute.slug == 'pain'
                              ? 'body'
                              : currentRoute.slug)
                          : (currentRoute.kind ==
                                  CommunicatorPageKind.intentionDirect
                              ? (currentRoute.intention ==
                                      CommunicationIntention.greeting
                                  ? 'greetings'
                                  : 'responses')
                              : null);
                      saved = await showQuickAddSentenceDialog(
                        context,
                        repository: repo,
                        registry: registry,
                        audioService: ref.read(audioServiceProvider),
                        defaultCategory:
                            defaultAddCategoryForRoute(currentRoute),
                        language: lang,
                        highContrast: hc,
                        intention: currentRoute.intention,
                        intentionCategorySlug: catSlug,
                        folderId: currentRoute.kind ==
                                CommunicatorPageKind.folderItems
                            ? currentRoute.folderId
                            : null,
                      );
                      break;
                  }

                  if (saved == true && context.mounted) {
                    invalidateTileProviders();
                  }
                }

                Future<String?> askEditOrMove() {
                  return showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(
                        kUiLanguage == 'am' ? 'ምን ላድርግ?' : 'What do you want to do?',
                      ),
                      actions: [
                        TextButton(
                          key: const Key('tile_choice_edit'),
                          onPressed: () => Navigator.of(ctx).pop('edit'),
                          child: Text(kUiLanguage == 'am' ? 'አስተካክል' : 'Edit'),
                        ),
                        TextButton(
                          key: const Key('tile_choice_move'),
                          onPressed: () => Navigator.of(ctx).pop('move'),
                          child: Text(kUiLanguage == 'am' ? 'አንቀሳቅስ' : 'Move'),
                        ),
                      ],
                    ),
                  );
                }

                Future<void> handleLongPressTile(
                  CommunicationTile tile, {
                  CommunicationIntention? intentionOverride,
                  String? categorySlug,
                  List<String>? orderedKeys,
                  bool skipChooser = false,
                }) async {
                  final styleNotifier =
                      ref.read(perTileStylesProvider.notifier);
                  final currentStyle =
                      ref.read(perTileStylesProvider)[tile.tileKey];
                  final effectiveCatSlug = categorySlug ??
                      (currentRoute.kind ==
                                  CommunicatorPageKind.intentionItems ||
                              currentRoute.kind == CommunicatorPageKind.category
                          ? currentRoute.slug
                          : currentRoute.kind ==
                                  CommunicatorPageKind.intentionDirect
                              ? (currentRoute.intention ==
                                      CommunicationIntention.greeting
                                  ? 'greetings'
                                  : 'responses')
                              : tile.communicatorCategory);
                  final List<String> effectiveKeys =
                      orderedKeys ?? ref.read(_activeGridKeysProvider);
                  final canReorder =
                      effectiveKeys.length > 1 && effectiveCatSlug.isNotEmpty;
                  // A long-press asks: Edit the tile, or Move it.
                  final choice = canReorder && !skipChooser
                      ? await askEditOrMove()
                      : 'edit';
                  if (!context.mounted || choice == null) return;
                  if (choice == 'move') {
                    ref.read(movingTileProvider.notifier).state = (
                      tile: tile,
                      categorySlug: effectiveCatSlug,
                      orderedKeys: List<String>.from(effectiveKeys),
                    );
                    return;
                  }
                  final changed = await showTileLongPressEditorDialog(
                    context,
                    tile: tile,
                    repository: ref.read(repositoryProvider),
                    tileRepository: ref.read(tileRepositoryProvider),
                    registry: ref.read(assetRegistryProvider),
                    audioService: ref.read(audioServiceProvider),
                    language: lang,
                    highContrast: hc,
                    gridColumns: currentStyle?.tileSize ?? 3,
                    textSize: currentStyle?.textSize ?? 1,
                    onUpdateGridColumns: (cols) =>
                        styleNotifier.setStyle(tile.tileKey, tileSize: cols),
                    onUpdateTextSize: (sz) =>
                        styleNotifier.setStyle(tile.tileKey, textSize: sz),
                    intention: intentionOverride ??
                        currentRoute.intention ??
                        _inferIntentionForTile(tile),
                    categorySlug: effectiveCatSlug,
                  );
                  if (changed == true && context.mounted) {
                    invalidateTileProviders();
                  }
                }

                Future<void> handleLongPressCategory(
                  Category cat,
                  CommunicationIntention intention,
                ) async {
                  final choice = await askEditOrMove();
                  if (!context.mounted || choice == null) return;
                  if (choice == 'move') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          kUiLanguage == 'am'
                              ? 'ምድቦችን ማንቀሳቀስ ገና አይቻልም። ሰቆችን ብቻ ነው ማንቀሳቀስ የሚቻለው።'
                              : 'Moving categories is not supported yet. Only tiles can be moved.',
                        ),
                      ),
                    );
                    return;
                  }
                  final styleKey = 'cat_${intention.key}_${cat.slug}';
                  final styleNotifier =
                      ref.read(perTileStylesProvider.notifier);
                  final currentStyle =
                      ref.read(perTileStylesProvider)[styleKey];
                  final customIcon = cat.icon?.trim();
                  final initialImg = (customIcon != null &&
                          (customIcon.startsWith('symbols/') ||
                              customIcon.startsWith('/') ||
                              (customIcon.length >= 3 &&
                                  customIcon[1] == ':') ||
                              customIcon.startsWith('data:') ||
                              customIcon.startsWith('blob:') ||
                              customIcon.startsWith('https://')))
                      ? customIcon
                      : _categorySymbolPath(cat.slug);
                  final changed = await showCategoryLongPressEditorDialog(
                    context,
                    category: cat,
                    initialImage: initialImg,
                    intention: intention,
                    repository: ref.read(repositoryProvider),
                    registry: ref.read(assetRegistryProvider),
                    language: lang,
                    highContrast: hc,
                    gridColumns: currentStyle?.tileSize ?? 3,
                    textSize: currentStyle?.textSize ?? 1,
                    onUpdateGridColumns: (cols) =>
                        styleNotifier.setStyle(styleKey, tileSize: cols),
                    onUpdateTextSize: (sz) =>
                        styleNotifier.setStyle(styleKey, textSize: sz),
                  );
                  if (changed == true && context.mounted) {
                    invalidateTileProviders();
                  }
                }

                Future<void> handleLongPressHub(
                  CommunicatorCategoryTile hubTile,
                ) async {
                  final choice = await askEditOrMove();
                  if (!context.mounted || choice == null) return;
                  if (choice == 'move') {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          kUiLanguage == 'am'
                              ? 'ምድቦችን ማንቀሳቀስ ገና አይቻልም። ሰቆችን ብቻ ነው ማንቀሳቀስ የሚቻለው።'
                              : 'Moving categories is not supported yet. Only tiles can be moved.',
                        ),
                      ),
                    );
                    return;
                  }
                  final styleKey = 'hub_${hubTile.slug}';
                  final styleNotifier =
                      ref.read(perTileStylesProvider.notifier);
                  final currentStyle =
                      ref.read(perTileStylesProvider)[styleKey];
                  final prefsMap =
                      ref.read(communicatorTilePrefsProvider).valueOrNull ??
                          const <String, CommunicatorTilePref>{};
                  final isHidden =
                      prefsMap['home_cat:${hubTile.slug}']?.isHidden ?? false;
                  final changed = await showHubLongPressEditorDialog(
                    context,
                    hubTile: hubTile,
                    tileRepository: ref.read(tileRepositoryProvider),
                    registry: ref.read(assetRegistryProvider),
                    language: lang,
                    highContrast: hc,
                    gridColumns: currentStyle?.tileSize ?? 3,
                    textSize: currentStyle?.textSize ?? 1,
                    onUpdateGridColumns: (cols) =>
                        styleNotifier.setStyle(styleKey, tileSize: cols),
                    onUpdateTextSize: (sz) =>
                        styleNotifier.setStyle(styleKey, textSize: sz),
                    isHidden: isHidden,
                  );
                  if (changed == true && context.mounted) {
                    invalidateTileProviders();
                  }
                }

                Future<void> handleLongPressFolder(
                  CommunicationFolder folder,
                ) async {
                  final styleKey = 'folder_${folder.id}';
                  final styleNotifier =
                      ref.read(perTileStylesProvider.notifier);
                  final currentStyle =
                      ref.read(perTileStylesProvider)[styleKey];
                  final changed = await showFolderLongPressEditorDialog(
                    context,
                    folder: folder,
                    repository: ref.read(repositoryProvider),
                    registry: ref.read(assetRegistryProvider),
                    language: lang,
                    highContrast: hc,
                    gridColumns: currentStyle?.tileSize ?? 3,
                    textSize: currentStyle?.textSize ?? 1,
                    onUpdateGridColumns: (cols) =>
                        styleNotifier.setStyle(styleKey, tileSize: cols),
                    onUpdateTextSize: (sz) =>
                        styleNotifier.setStyle(styleKey, textSize: sz),
                  );
                  if (changed == true && context.mounted) {
                    invalidateTileProviders();
                  }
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
                        ..showSnackBar(
                            SnackBar(content: Text(strings.pinWrong)));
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
                  onTapTile: (
                    tile, {
                    String? selectedKeyOverride,
                    CommunicationIntention? intentionOverride,
                  }) async {
                    if (editMode) {
                      if (currentRoute.kind ==
                          CommunicatorPageKind.sentenceHub) {
                        final catList = ref
                                .read(communicatorHubSentenceTilesProvider((
                                  hubSlug: currentRoute.slug,
                                  subSlug:
                                      currentRoute.subCategorySlug ?? 'all',
                                  includeHidden: true,
                                )))
                                .valueOrNull ??
                            <CommunicationTile>[tile];
                        await openTileEditActions(tile, catList, null);
                        return;
                      }
                      if (currentRoute.kind == CommunicatorPageKind.category &&
                          currentRoute.slug.startsWith('word_sub:')) {
                        final catList = ref
                                .read(communicatorWordSubCategoryTilesProvider((
                                  subSlug:
                                      currentRoute.subCategorySlug ?? 'all',
                                  includeHidden: true,
                                )))
                                .valueOrNull ??
                            <CommunicationTile>[tile];
                        await openTileEditActions(tile, catList, null);
                        return;
                      }
                      if (currentRoute.kind == CommunicatorPageKind.phrases &&
                          currentRoute.subCategorySlug != null &&
                          currentRoute.subCategorySlug != 'all') {
                        final catList = ref
                                .read(communicatorHubSentenceTilesProvider((
                                  hubSlug: 'all',
                                  subSlug: currentRoute.subCategorySlug!,
                                  includeHidden: true,
                                )))
                                .valueOrNull ??
                            <CommunicationTile>[tile];
                        await openTileEditActions(tile, catList, null);
                        return;
                      }
                      final catSlug = currentRoute.kind ==
                              CommunicatorPageKind.category
                          ? currentRoute.slug
                          : (currentRoute.kind == CommunicatorPageKind.favorites
                              ? 'favorites'
                              : tile.communicatorCategory);
                      final catList = currentRoute.kind ==
                              CommunicatorPageKind.favorites
                          ? (ref
                                  .read(communicatorFavoritesProvider)
                                  .valueOrNull ??
                              <CommunicationTile>[tile])
                          : (ref
                                  .read(communicatorCategoryTilesEditProvider(
                                      catSlug))
                                  .valueOrNull ??
                              <CommunicationTile>[tile]);
                      await openTileEditActions(tile, catList, catSlug);
                      return;
                    }
                    await handleSpeakTile(
                      tile,
                      selectedKeyOverride: selectedKeyOverride,
                      intentionOverride: currentRoute.intention,
                    );
                  },
                  onToggleFavorite: handleToggleFavorite,
                  onLongPressTile: handleLongPressTile,
                  onLongPressCategory: handleLongPressCategory,
                  onLongPressHub: handleLongPressHub,
                  onLongPressFolder: handleLongPressFolder,
                  onTapOneTapSubtile: handleOneTapSubtile,
                  onEditHomeCategory: (cat) =>
                      openCategoryFolderEditor(cat, overridePrefix: 'home_cat'),
                  onEditWordsCategory: (cat) =>
                      openCategoryFolderEditor(cat, overridePrefix: 'word_cat'),
                  onEditRequestsSubtile: openRequestsSubtileEdit,
                  onInvalidate: invalidateTileProviders,
                );

                final displayedSentenceText = !engineState.isEmpty
                    ? engineState.displayText
                    : sentenceState.text;

                final breadcrumbSegments = navStack
                    .skip(1)
                    .map((r) => r.titleFor(lang).trim())
                    .where((t) => t.isNotEmpty)
                    .toList();
                final directoryPath = breadcrumbSegments.isEmpty
                    ? null
                    : '${breadcrumbSegments.join('/')}/';

                Widget? directoryBar;
                if (!isMobile) {
                  if (directoryPath != null) {
                    directoryBar = Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        key: const Key('communicator_directory_bar'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: hc
                              ? const Color(0xFF1F2937)
                              : const Color(0xFFEFF4FA),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                hc ? Colors.white54 : const Color(0xFFD5DCE6),
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Text(
                            directoryPath,
                            key: const Key('communicator_directory_path'),
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: CommunicatorPalette.primaryText(
                                  highContrast: hc),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                } else if (canPop || directoryPath != null) {
                  directoryBar = Row(
                    key: const Key('communicator_directory_bar'),
                    children: [
                      if (canPop) ...[
                        OutlinedButton(
                          key: const Key('communicator_back_button'),
                          onPressed: () {
                            if (quickWordsOpen) {
                              ref
                                  .read(quickWordsMenuOpenProvider.notifier)
                                  .state = false;
                            } else {
                              ref
                                  .read(communicatorNavProvider.notifier)
                                  .popRoute();
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                hc ? const Color(0xFF1F2937) : Colors.white,
                            foregroundColor: CommunicatorPalette.primaryText(
                                highContrast: hc),
                            side: BorderSide(
                              color:
                                  hc ? Colors.white54 : const Color(0xFFD5DCE6),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: const Size(0, 34),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            strings.back,
                            style: TextStyle(
                              fontFamily: 'Menbere',
                              fontSize: spec.isPhoneLandscape ? 12.5 : 13.5,
                              fontWeight: FontWeight.w700,
                              color: CommunicatorPalette.primaryText(
                                  highContrast: hc),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (directoryPath != null)
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: hc
                                  ? const Color(0xFF1F2937)
                                  : const Color(0xFFEFF4FA),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: hc
                                    ? Colors.white54
                                    : const Color(0xFFD5DCE6),
                              ),
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Text(
                                directoryPath,
                                key: const Key('communicator_directory_path'),
                                maxLines: 1,
                                style: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: spec.isPhoneLandscape ? 12.5 : 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: CommunicatorPalette.primaryText(
                                      highContrast: hc),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }

                final header = CommunicatorSentenceBar(
                  spec: spec,
                  strings: strings,
                  sentenceText: displayedSentenceText,
                  // On phones the directory bar shows Back whenever a page
                  // can pop; the sentence bar only adds one to close search
                  // or quick words, so Back never appears twice.
                  canPop: isMobile
                      ? (!canPop && (inlineSearchOpen || quickWordsOpen))
                      : canPop,
                  isSpeaking: isSpeaking,
                  highContrast: hc,
                  language: lang,
                  searchableTiles: searchTiles,
                  screenTitle: null,
                  showKeyboardButton: !isMobile && settings.showAmharicKeyboard,
                  onOpenKeyboard: !isMobile ? handleOpenKeyboard : null,
                  hasDeletableToken: !engineState.isEmpty,
                  onDeleteLast: handleDeleteLastSentenceBar,
                  onOpenSearch: isMobile
                      ? null
                      : () {
                          ref.read(offlineSearchQueryProvider.notifier).state =
                              '';
                          ref.read(communicatorNavProvider.notifier).pushRoute(
                                const CommunicatorRoute(
                                  kind: CommunicatorPageKind.search,
                                  slug: 'search',
                                  colorValue: CommunicatorPalette.neutralColor,
                                  titlesByLang: <String, String>{
                                    'am': 'ፍለጋ',
                                    'en': 'Search',
                                    'om': 'Barbaacha',
                                    'ti': 'ድለያ',
                                  },
                                ),
                              );
                        },
                  onSelectSuggestion: (tile) async {
                    if (!context.mounted) return;
                    if (editMode) {
                      ref
                          .read(communicatorSentenceProvider.notifier)
                          .setSentence(
                            text: tile.displayLabel(lang),
                            builtSentence: null,
                            activeTile: tile,
                            selectedKey: tile.tileKey,
                          );
                      return;
                    }
                    await handleSpeakTile(
                      tile,
                      selectedKeyOverride: tile.tileKey,
                      intentionOverride: _inferIntentionForTile(tile),
                    );
                  },
                  onSpeakCustomText: (typedText) async {
                    final clean = typedText.trim();
                    if (clean.isEmpty) return;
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
                    await ref
                        .read(communicatorSpeechServiceProvider)
                        .speakSentence(built);
                  },
                  onBack: () {
                    if (quickWordsOpen) {
                      ref.read(quickWordsMenuOpenProvider.notifier).state =
                          false;
                    } else if (inlineSearchOpen) {
                      ref.read(inlineSearchOpenProvider.notifier).state = false;
                    } else {
                      ref.read(communicatorNavProvider.notifier).popRoute();
                    }
                  },
                  onGoHome: () {
                    ref.read(quickWordsMenuOpenProvider.notifier).state = false;
                    ref.read(inlineSearchOpenProvider.notifier).state = false;
                    ref.read(communicatorNavProvider.notifier).resetHome();
                  },
                  isOnSearchPage: inlineSearchOpen ||
                      currentRoute.kind == CommunicatorPageKind.search,
                  onSpeak: handleSpeakSentenceBar,
                  onStop: () =>
                      ref.read(communicatorSpeechServiceProvider).stop(),
                  onClear: handleClearSentenceBar,
                  onQuickAdd: handleQuickAdd,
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
                    yesImagePath: yesTile?.imagePath ?? 'symbols/yes.png',
                    yesIsPlaceholder: yesTile?.placeholderSymbol ?? false,
                    noImagePath: noTile?.imagePath ?? 'symbols/no.png',
                    noIsPlaceholder: noTile?.placeholderSymbol ?? false,
                    helpImagePath: helpTile?.imagePath ?? 'symbols/help_me.png',
                    helpIsPlaceholder: helpTile?.placeholderSymbol ?? false,
                    editMode: editMode,
                    minButtonSize: spec.yesNoHelpHeight,
                    labelFontSize: spec.baseLabelFontSize,
                    selectedSlug: sentenceState.selectedKey,
                    highContrast: hc,
                    touchDelayMs: settings.touchDelayMs,
                    onTapYes: () {
                      if (yesTile == null) return;
                      if (editMode) {
                        openTileEditActions(
                          yesTile,
                          const <CommunicationTile>[],
                          null,
                          allowHide: false,
                        );
                      } else {
                        handleSpeakTile(
                          yesTile,
                          intentionOverride: CommunicationIntention.response,
                        );
                      }
                    },
                    onTapNo: () {
                      if (noTile == null) return;
                      if (editMode) {
                        openTileEditActions(
                          noTile,
                          const <CommunicationTile>[],
                          null,
                          allowHide: false,
                        );
                      } else {
                        handleSpeakTile(
                          noTile,
                          intentionOverride: CommunicationIntention.response,
                        );
                      }
                    },
                    onTapHelp: () {
                      if (helpTile == null) return;
                      if (editMode) {
                        openTileEditActions(
                          helpTile,
                          const <CommunicationTile>[],
                          null,
                          allowHide: false,
                        );
                      } else {
                        handleSpeakTile(
                          helpTile,
                          intentionOverride: CommunicationIntention.request,
                        );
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
                            'Caregiver Edit Mode: tap any tile or Edit badge to change picture, audio & labels.',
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
                          key: const Key('edit_bar_caregiver_dashboard'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const CaregiverDashboardScreen(),
                              ),
                            );
                          },
                          child: Text(
                            'Dashboard',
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
                              await ref
                                  .read(audioServiceProvider)
                                  .speak([pItem]);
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

                final bottomMenu = CommunicatorOverlappedBottomMenu(
                  spec: spec,
                  strings: strings,
                  highContrast: hc,
                  isHomeActive: currentRoute.kind == CommunicatorPageKind.home,
                  isSearchOpen: inlineSearchOpen,
                  isQuickWordsOpen: quickWordsOpen,
                  onHome: () {
                    ref.read(quickWordsMenuOpenProvider.notifier).state = false;
                    ref.read(inlineSearchOpenProvider.notifier).state = false;
                    ref.read(communicatorNavProvider.notifier).resetHome();
                  },
                  onToggleSearch: () {
                    ref.read(quickWordsMenuOpenProvider.notifier).state = false;
                    final next = !ref.read(inlineSearchOpenProvider);
                    if (next) {
                      ref.read(offlineSearchQueryProvider.notifier).state = '';
                    }
                    ref.read(inlineSearchOpenProvider.notifier).state = next;
                  },
                  onToggleQuickWords: () {
                    ref.read(inlineSearchOpenProvider.notifier).state = false;
                    ref.read(quickWordsMenuOpenProvider.notifier).state =
                        !ref.read(quickWordsMenuOpenProvider);
                  },
                  onQuickAdd: () {
                    ref.read(quickWordsMenuOpenProvider.notifier).state = false;
                    if (inlineSearchOpen) {
                      ref.read(inlineSearchOpenProvider.notifier).state = false;
                    }
                    handleQuickAdd();
                  },
                  onSettings: () {
                    ref.read(quickWordsMenuOpenProvider.notifier).state = false;
                    if (inlineSearchOpen) {
                      ref.read(inlineSearchOpenProvider.notifier).state = false;
                    }
                    handleOpenSettings();
                  },
                );

                final movingTile = ref.watch(movingTileProvider);
                final moveBanner = movingTile == null
                    ? null
                    : Container(
                        key: const Key('tile_move_mode_banner'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: hc
                              ? const Color(0xFF1F2937)
                              : const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: hc ? Colors.white : const Color(0xFF0284C7),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                kUiLanguage == 'am'
                                    ? 'ቦታ ለመቀየር ሌላ ካርድ ይንኩ'
                                    : 'Tap another tile to swap positions',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: hc
                                      ? Colors.white
                                      : const Color(0xFF0369A1),
                                ),
                              ),
                            ),
                            TextButton(
                              key: const Key('tile_move_cancel_btn'),
                              onPressed: () => ref
                                  .read(movingTileProvider.notifier)
                                  .state = null,
                              child: Text(kUiLanguage == 'am' ? 'ተው' : 'Cancel'),
                            ),
                          ],
                        ),
                      );

                final inlineSearchPanel = (isMobile && inlineSearchOpen)
                    ? Positioned.fill(
                        child: _MobileOverlappedSearchOverlay(
                          spec: spec,
                          strings: strings,
                          language: lang,
                          highContrast: hc,
                          currentRoute: currentRoute,
                          selectedKey: sentenceState.selectedKey,
                          onClose: () => ref
                              .read(inlineSearchOpenProvider.notifier)
                              .state = false,
                          onTapTile: (tile) => handleSpeakTile(
                            tile,
                            intentionOverride: _inferIntentionForTile(tile),
                          ),
                        ),
                      )
                    : null;

                // A Record on the no-sound message asks to open the tile editor.
                final recordRequest = ref.watch(recordSoundRequestProvider);
                if (recordRequest != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!context.mounted) return;
                    ref.read(recordSoundRequestProvider.notifier).state = null;
                    handleLongPressTile(recordRequest, skipChooser: true);
                  });
                }

                return Center(
                  child: ConstrainedBox(
                    key: const Key('communicator_centered_shell'),
                    constraints: BoxConstraints(maxWidth: spec.maxContentWidth),
                    child: Padding(
                      // Phones: no bottom padding, so tiles run down to the
                      // system nav bar and the menu floats over them.
                      padding: isMobile
                          ? spec.outerPadding.copyWith(bottom: 0)
                          : spec.outerPadding,
                      child: !isMobile
                          ? Column(
                              children: [
                                header,
                                if (directoryBar != null) ...[
                                  const SizedBox(height: 6),
                                  directoryBar,
                                ],
                                if (editBanner != null) ...[
                                  const SizedBox(height: 6),
                                  editBanner,
                                ],
                                if (moveBanner != null) ...[
                                  const SizedBox(height: 6),
                                  moveBanner,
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
                            )
                          : Column(
                              // Phones keep the sentence bar (message + Speak)
                              // and the fixed Yes / No / Help bar on screen:
                              // core words must stay in one fixed place.
                              children: [
                                header,
                                if (directoryBar != null) ...[
                                  SizedBox(
                                      height: spec.isPhoneLandscape ? 4 : 6),
                                  directoryBar,
                                ],
                                if (editBanner != null) ...[
                                  const SizedBox(height: 6),
                                  editBanner,
                                ],
                                if (moveBanner != null) ...[
                                  const SizedBox(height: 6),
                                  moveBanner,
                                ],
                                SizedBox(height: spec.gridSpacing),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Positioned.fill(
                                                child: middleContent),
                                              if (inlineSearchPanel != null)
                                                inlineSearchPanel,
                                              if (quickWordsOpen) ...[
                                                Positioned.fill(
                                                  child: GestureDetector(
                                                    behavior: HitTestBehavior.translucent,
                                                    onTap: () => ref
                                                        .read(quickWordsMenuOpenProvider
                                                            .notifier)
                                                        .state = false,
                                                    child: ColoredBox(
                                                      color: Colors.black
                                                          .withValues(alpha: 0.14),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  left: 0,
                                                  right: 0,
                                                  bottom: 0,
                                                  child: Material(
                                                    key: const Key(
                                                      'communicator_quick_words_dropup',
                                                    ),
                                                    color: CommunicatorPalette
                                                        .surfaceBackground(
                                                      highContrast: hc,
                                                    ),
                                                    elevation: hc ? 0 : 12,
                                                    shadowColor: const Color(0x330F172A),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(18),
                                                      side: BorderSide(
                                                        color: hc
                                                            ? Colors.white70
                                                            : const Color(0xFFCBD5E1),
                                                        width: hc ? 2.0 : 1.2,
                                                      ),
                                                    ),
                                                    clipBehavior: Clip.antiAlias,
                                                    child: Padding(
                                                      padding: const EdgeInsets.all(8),
                                                      child: SizedBox(
                                                        height: spec.yesNoHelpHeight + 4,
                                                        child: buildFixedBar(
                                                            Axis.horizontal),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                          ],
                                        ),
                                      ),
                                      // Phone landscape: Yes / No / Help stand
                                      // in a fixed column beside the tiles.
                                      if (spec.isPhoneLandscape) ...[
                                        SizedBox(width: spec.gridSpacing),
                                        SizedBox(
                                          width: spec.yesNoHelpSideWidth,
                                          child: buildFixedBar(Axis.vertical),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (!spec.isPhoneLandscape) ...[
                                  SizedBox(height: spec.gridSpacing),
                                  SizedBox(
                                    height: spec.yesNoHelpHeight,
                                    child: buildFixedBar(Axis.horizontal),
                                  ),
                                ],
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: spec.isPhoneLandscape ? 4 : 6,
                                    bottom: spec.isPhoneLandscape ? 6 : 8,
                                  ),
                                  child: bottomMenu,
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
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
      CommunicationIntention? intentionOverride,
    }) onTapTile,
    required Future<void> Function(
      CommunicationTile tile, {
      CommunicationIntention? intentionOverride,
    }) onToggleFavorite,
    required Future<void> Function(
      CommunicationTile tile, {
      CommunicationIntention? intentionOverride,
      String? categorySlug,
    }) onLongPressTile,
    required Future<void> Function(
      Category cat,
      CommunicationIntention intention,
    ) onLongPressCategory,
    required Future<void> Function(CommunicatorCategoryTile hubTile)
        onLongPressHub,
    required Future<void> Function(CommunicationFolder folder)
        onLongPressFolder,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onTapOneTapSubtile,
    required Future<void> Function(CommunicatorCategoryTile cat)
        onEditHomeCategory,
    required Future<void> Function(CommunicatorCategoryTile cat)
        onEditWordsCategory,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onEditRequestsSubtile,
    required VoidCallback onInvalidate,
  }) {
    switch (route.kind) {
      case CommunicatorPageKind.home:
        return _buildMainHubGrid(
          ref: ref,
          spec: spec,
          language: language,
          selectedKey: selectedKey,
          highContrast: highContrast,
          editMode: editMode,
          onTapTile: onTapTile,
          onLongPressTile: (tile) => onLongPressTile(
            tile,
            intentionOverride: _inferIntentionForTile(tile),
            categorySlug: tile.communicatorCategory,
          ),
          onEditCategory: onEditHomeCategory,
          onLongPressHub: onLongPressHub,
          onLongPressFolder: onLongPressFolder,
        );

      case CommunicatorPageKind.intentionDirect:
        final intention = route.intention ?? CommunicationIntention.greeting;
        final directAsync = ref.watch(intentionDirectTilesProvider(intention));
        return directAsync.when(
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
            onTapTile: (tile, {selectedKeyOverride}) => onTapTile(
              tile,
              selectedKeyOverride: selectedKeyOverride,
              intentionOverride: intention,
            ),
            onToggleFavorite: (tile) =>
                onToggleFavorite(tile, intentionOverride: intention),
            onLongPressTile: (tile) => onLongPressTile(
              tile,
              intentionOverride: intention,
              categorySlug: intention == CommunicationIntention.greeting
                  ? 'greetings'
                  : 'responses',
            ),
          ),
        );

      case CommunicatorPageKind.requestSubHubs:
        return _buildRequestSubHubsGrid(
          ref: ref,
          spec: spec,
          language: language,
          highContrast: highContrast,
        );

      case CommunicatorPageKind.intentionCategories:
        final intention = route.intention ?? CommunicationIntention.request;
        final isGiveMe = intention == CommunicationIntention.request &&
            route.requestMode == 'give_me';
        final catsAsync = isGiveMe
            ? ref.watch(giveMeCategoriesProvider)
            : ref.watch(intentionCategoriesProvider(intention));
        return catsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (categories) => _buildIntentionCategoriesGrid(
            intention: intention,
            requestMode: route.requestMode,
            categories: categories,
            ref: ref,
            spec: spec,
            language: language,
            emptyMessage: strings.emptyCategory,
            highContrast: highContrast,
            onLongPressCategory: onLongPressCategory,
          ),
        );

      case CommunicatorPageKind.intentionItems:
        final intention = route.intention ?? CommunicationIntention.request;
        final resolvedSlug = route.slug == 'pain' ? 'body' : route.slug;
        final isGiveMe = intention == CommunicationIntention.request &&
            route.requestMode == 'give_me';
        final itemsAsync = isGiveMe
            ? ref.watch(giveMeCategoryTilesProvider(resolvedSlug))
            : ref.watch(
                intentionCategoryTilesProvider((
                  intention: intention,
                  categorySlug: resolvedSlug,
                )),
              );
        return itemsAsync.when(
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
            onTapTile: (tile, {selectedKeyOverride}) => onTapTile(
              tile,
              selectedKeyOverride: selectedKeyOverride,
              intentionOverride: intention,
            ),
            onToggleFavorite: (tile) =>
                onToggleFavorite(tile, intentionOverride: intention),
            onLongPressTile: (tile) => onLongPressTile(
              tile,
              intentionOverride: intention,
              categorySlug: resolvedSlug,
            ),
          ),
        );

      case CommunicatorPageKind.hubSubCategories:
        return _buildHubSubCategoriesGrid(
          parentRoute: route,
          ref: ref,
          spec: spec,
          language: language,
          highContrast: highContrast,
          editMode: editMode,
        );

      case CommunicatorPageKind.words:
        final wordsAsync = ref.watch(communicatorWordsCategoriesProvider);
        return wordsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('$err')),
          data: (categories) => _buildWordsGrid(
            categories: categories,
            ref: ref,
            spec: spec,
            language: language,
            highContrast: highContrast,
            editMode: editMode,
            onEditCategory: onEditWordsCategory,
          ),
        );

      case CommunicatorPageKind.sentenceHub:
        final sentencesAsync = ref.watch(
          communicatorHubSentenceTilesProvider((
            hubSlug: route.slug,
            subSlug: route.subCategorySlug ?? 'all',
            includeHidden: editMode,
          )),
        );
        return sentencesAsync.when(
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
            onTapTile: onTapTile,
            onLongPressTile: (tile) => onLongPressTile(tile),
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
            editMode: editMode,
            onTapOneTapSubtile: onTapOneTapSubtile,
            onEditSubtile: onEditRequestsSubtile,
          ),
        );

      case CommunicatorPageKind.category:
        if (route.slug == 'my_custom_tiles') {
          final customAsync = ref.watch(communicatorCustomTilesProvider);
          return customAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('$err')),
            data: (tiles) => _buildItemGrid(
              tiles: tiles,
              colorValue: route.colorValue,
              spec: spec,
              language: language,
              emptyMessage: kUiLanguage == 'am'
                  ? 'እስካሁን የተጨመረ ካርድ የለም። + ይጫኑ።'
                  : 'No custom tiles added yet. Tap + to add one.',
              selectedKey: selectedKey,
              highContrast: highContrast,
              editMode: editMode,
              onTapTile: onTapTile,
              onToggleFavorite: (tile) => onToggleFavorite(tile),
              onLongPressTile: (tile) => onLongPressTile(
                tile,
                categorySlug: tile.communicatorCategory,
              ),
            ),
          );
        }
        final tilesAsync = route.slug.startsWith('word_sub:')
            ? ref.watch(
                communicatorWordSubCategoryTilesProvider((
                  subSlug: route.subCategorySlug ?? 'all',
                  includeHidden: editMode,
                )),
              )
            : ref.watch(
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
            onTapTile: onTapTile,
            onLongPressTile: (tile) => onLongPressTile(
              tile,
              categorySlug: route.slug,
            ),
          ),
        );

      case CommunicatorPageKind.favorites:
        final activeTab = ref.watch(favoritesTabProvider);
        final subSlug = route.subCategorySlug;
        final favAsync = (subSlug != null && subSlug != 'all')
            ? ref.watch(
                communicatorFavoriteSubCategoryTilesProvider((
                  subSlug: subSlug,
                  includeHidden: editMode,
                )),
              )
            : ref.watch(communicatorFavoritesProvider);
        final favRecords =
            ref.watch(communicatorFavoriteRecordsProvider).valueOrNull ??
                const <String, FavoriteRecord>{};
        final recentAsync = ref.watch(communicatorRecentTilesProvider);
        final foldersAsync = ref.watch(communicationFoldersProvider);

        return Builder(builder: (insetCtx) {
        // On mobile the Back/breadcrumb bar floats over this page; the
        // inset it reserves is exposed through MediaQuery padding.
        final topInset = MediaQuery.paddingOf(insetCtx).top;
        return Column(
          key: const Key('favorites_screen_view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(12, topInset + 8, 12, 8),
              // One scrollable row, so large text never pushes the page down.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 10,
                children: [
                  ChoiceChip(
                    key: const Key('favorites_tab_starred'),
                    showCheckmark: false,
                    selected: activeTab == 'starred',
                    selectedColor: highContrast
                        ? Colors.white
                        : const Color(CommunicatorPalette.neutralColor),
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
                  ChoiceChip(
                    key: const Key('favorites_tab_recent'),
                    showCheckmark: false,
                    selected: activeTab == 'recent',
                    selectedColor: highContrast
                        ? Colors.white
                        : const Color(CommunicatorPalette.neutralColor),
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
                  ChoiceChip(
                    key: const Key('favorites_tab_folders'),
                    showCheckmark: false,
                    selected: activeTab == 'folders',
                    selectedColor: highContrast
                        ? Colors.white
                        : const Color(CommunicatorPalette.neutralColor),
                    label: Text(
                      strings.foldersTab,
                      style: TextStyle(
                        fontFamily: 'Menbere',
                        fontWeight: FontWeight.w700,
                        color: activeTab == 'folders'
                            ? (highContrast ? Colors.black : Colors.white)
                            : CommunicatorPalette.primaryText(
                                highContrast: highContrast),
                      ),
                    ),
                    onSelected: (_) =>
                        ref.read(favoritesTabProvider.notifier).state = 'folders',
                  ),
                ],
                ),
              ),
            ),
            if ((activeTab == 'recent' || activeTab == 'folders') && editMode)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: OutlinedButton(
                  key: activeTab == 'recent'
                      ? const Key('favorites_clear_recent_btn')
                      : const Key('folders_manage_btn'),
                  onPressed: () async {
                    if (activeTab == 'recent') {
                      await ref.read(tileRepositoryProvider).clearRecents();
                      onInvalidate();
                    } else {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CategoryManagementScreen(
                            initialTab: 'folders',
                          ),
                        ),
                      );
                    }
                  },
                  child: Text(
                    activeTab == 'recent' ? 'Clear Recent' : 'Manage Folders',
                    style: TextStyle(
                      fontFamily: 'Menbere',
                      color: CommunicatorPalette.primaryText(
                          highContrast: highContrast),
                    ),
                  ),
                ),
              ),
            SizedBox(height: spec.gridSpacing),
            Expanded(
              child: MediaQuery.removePadding(
                context: insetCtx,
                removeTop: true,
                child: activeTab == 'folders'
                  ? foldersAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (err, _) => Center(child: Text('$err')),
                      data: (folders) {
                        if (folders.isEmpty) {
                          return Center(
                            child: Text(
                              strings.emptyFolders,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontSize: spec.baseLabelFontSize + 1,
                                color: CommunicatorPalette.mutedText(
                                    highContrast: highContrast),
                              ),
                            ),
                          );
                        }
                        return LayoutBuilder(
                          builder: (ctx, constraints) {
                            final cols = spec.computeRequestsColumns(
                              constraints.maxWidth,
                            );
                            final tileW = (constraints.maxWidth -
                                    (cols - 1) * spec.gridSpacing) /
                                cols;
                            final tileH = spec.computeTileHeight(
                              tileW,
                              availableHeight: constraints.maxHeight,
                              isRequestsHub: true,
                            );
                            return GridView.builder(
                              key: const Key('folders_browser_grid'),
                              cacheExtent: 300,
                              itemCount: folders.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: spec.gridSpacing,
                                mainAxisSpacing: spec.gridSpacing,
                                mainAxisExtent: tileH,
                              ),
                              itemBuilder: (ctx, index) {
                                final folder = folders[index];
                                final folderLabel = switch (language) {
                                  'en' =>
                                    (folder.nameEn?.trim().isNotEmpty ?? false)
                                        ? folder.nameEn!
                                        : folder.nameAm,
                                  'om' =>
                                    (folder.nameOm?.trim().isNotEmpty ?? false)
                                        ? folder.nameOm!
                                        : folder.nameAm,
                                  'ti' =>
                                    (folder.nameTi?.trim().isNotEmpty ?? false)
                                        ? folder.nameTi!
                                        : folder.nameAm,
                                  _ => folder.nameAm,
                                };
                                return CommunicatorTileCard(
                                  key: Key('folder_browser_tile_${folder.id}'),
                                  tileKey: 'folder_${folder.id}',
                                  slug: 'folder_${folder.id}',
                                  label: folderLabel,
                                  imagePath:
                                      folder.iconPath ?? 'symbols/all_core.png',
                                  isPlaceholder: false,
                                  showOneTapDot: false,
                                  categoryColorValue: folder.color,
                                  highContrast: highContrast,
                                  labelFontSize: spec.baseLabelFontSize,
                                  minTouchTarget: spec.minTileSize,
                                  editMode: false,
                                  onActivate: () {
                                    if (folder.id == null) return;
                                    ref
                                        .read(communicatorNavProvider.notifier)
                                        .pushRoute(
                                          CommunicatorRoute(
                                            kind: CommunicatorPageKind
                                                .folderItems,
                                            slug: 'folder_${folder.id}',
                                            folderId: folder.id,
                                            colorValue: folder.color,
                                            titlesByLang: <String, String>{
                                              'am': folder.nameAm,
                                              if (folder.nameEn?.isNotEmpty ??
                                                  false)
                                                'en': folder.nameEn!,
                                              if (folder.nameOm?.isNotEmpty ??
                                                  false)
                                                'om': folder.nameOm!,
                                              if (folder.nameTi?.isNotEmpty ??
                                                  false)
                                                'ti': folder.nameTi!,
                                            },
                                          ),
                                        );
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                    )
                  : (activeTab == 'recent' ? recentAsync : favAsync).when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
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
                        onTapTile: (tile, {selectedKeyOverride}) {
                          final storedIntent = CommunicationIntention.tryParse(
                            favRecords[tile.tileKey]?.defaultIntention,
                          );
                          return onTapTile(
                            tile,
                            selectedKeyOverride: selectedKeyOverride,
                            intentionOverride:
                                storedIntent ?? _inferIntentionForTile(tile),
                          );
                        },
                        onToggleFavorite: (tile) => onToggleFavorite(tile),
                        onLongPressTile: (tile) {
                          final storedIntent = CommunicationIntention.tryParse(
                            favRecords[tile.tileKey]?.defaultIntention,
                          );
                          return onLongPressTile(
                            tile,
                            intentionOverride:
                                storedIntent ?? _inferIntentionForTile(tile),
                          );
                        },
                      ),
                    ),
              ),
            ),
          ],
        );
        });

      case CommunicatorPageKind.folderItems:
        final folderId = route.folderId;
        if (folderId == null) {
          return Center(child: Text(strings.emptyCategory));
        }
        final folderTilesAsync = ref.watch(folderTilesProvider(folderId));
        return folderTilesAsync.when(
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
            onTapTile: (tile, {selectedKeyOverride}) => onTapTile(
              tile,
              selectedKeyOverride: selectedKeyOverride,
              intentionOverride: _inferIntentionForTile(tile),
            ),
            onToggleFavorite: (tile) => onToggleFavorite(tile),
            onLongPressTile: (tile) => onLongPressTile(
              tile,
              intentionOverride: _inferIntentionForTile(tile),
            ),
          ),
        );

      case CommunicatorPageKind.search:
        return _OfflineSearchView(
          spec: spec,
          strings: strings,
          language: language,
          highContrast: highContrast,
          editMode: editMode,
          selectedKey: selectedKey,
          favoriteRecords:
              ref.watch(communicatorFavoriteRecordsProvider).valueOrNull ??
                  const <String, FavoriteRecord>{},
          onTapTile: (tile) => onTapTile(
            tile,
            intentionOverride: _inferIntentionForTile(tile),
          ),
          onToggleFavorite: (tile) => onToggleFavorite(tile),
          onLongPressTile: (tile) => onLongPressTile(
            tile,
            intentionOverride: _inferIntentionForTile(tile),
          ),
          onOpenCategory: (cat) {
            ref
                .read(communicationEngineProvider.notifier)
                .selectIntention(CommunicationIntention.request);
            ref
                .read(communicationEngineProvider.notifier)
                .selectCategory(cat.slug);
            final reqDest = _mainHubDestinations.firstWhere(
              (d) => d.slug == 'request',
            );
            ref
                .read(communicatorNavProvider.notifier)
                .setStack(<CommunicatorRoute>[
              const CommunicatorRoute.home(),
              CommunicatorRoute(
                kind: reqDest.kind,
                slug: reqDest.slug,
                intention: reqDest.intention,
                colorValue: reqDest.colorValue,
                titlesByLang: reqDest.titlesByLang,
              ),
              CommunicatorRoute(
                kind: CommunicatorPageKind.intentionItems,
                slug: cat.slug,
                intention: CommunicationIntention.request,
                colorValue: cat.color,
                titlesByLang: <String, String>{
                  'am': cat.nameAm,
                  'en': cat.nameEn,
                  'om': cat.nameOm ?? cat.nameAm,
                  'ti': cat.nameTi ?? cat.nameAm,
                },
              ),
            ]);
          },
        );

      case CommunicatorPageKind.phrases:
        final subSlug = route.subCategorySlug;
        if (subSlug != null && subSlug != 'all') {
          final filteredAsync = ref.watch(
            communicatorHubSentenceTilesProvider((
              hubSlug: 'all',
              subSlug: subSlug,
              includeHidden: editMode,
            )),
          );
          return filteredAsync.when(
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
              onTapTile: onTapTile,
              onLongPressTile: (tile) => onLongPressTile(
                tile,
                categorySlug: 'phrases',
              ),
            ),
          );
        }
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
          selectedKey: selectedKey,
          customPhraseTiles: customPhrases,
          onTapTile: (tile) => onTapTile(tile),
        );
    }
  }

  Widget _buildMainHubGrid({
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required String? selectedKey,
    required bool highContrast,
    required bool editMode,
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
      CommunicationIntention? intentionOverride,
    }) onTapTile,
    required Future<void> Function(CommunicationTile tile) onLongPressTile,
    required Future<void> Function(CommunicatorCategoryTile cat) onEditCategory,
    required Future<void> Function(CommunicatorCategoryTile hubTile)
        onLongPressHub,
    required Future<void> Function(CommunicationFolder folder)
        onLongPressFolder,
  }) {
    final coreTiles =
        ref.watch(communicatorCoreHomeTilesProvider).valueOrNull ??
            const <CommunicationTile>[];
    final userFolders = ref.watch(communicationFoldersProvider).valueOrNull ??
        const <CommunicationFolder>[];
    final perTileStyles = ref.watch(perTileStylesProvider);
    final tilePrefs = ref.watch(communicatorTilePrefsProvider).valueOrNull ??
        const <String, CommunicatorTilePref>{};
    final visibleDestinations = _mainHubDestinations
        .where((d) =>
            editMode || tilePrefs['home_cat:${d.slug}']?.isHidden != true)
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = spec.gridSpacing;
        final cols = spec.computeHubColumns(constraints.maxWidth);
        final totalHubCount = visibleDestinations.length + userFolders.length;
        final rowCount = (totalHubCount / cols).ceil();
        final freqStripHeight =
            spec.isPhoneLandscape ? 76.0 : (spec.isTablet ? 104.0 : 88.0);
        final freqTileWidth =
            spec.isPhoneLandscape ? 88.0 : (spec.isTablet ? 108.0 : 92.0);
        final stripTotalHeight =
            coreTiles.isEmpty ? 0.0 : (freqStripHeight + gap);
        // On mobile the bottom menu floats over this grid; MediaQuery padding
        // carries the space it needs so the last tile ends above it.
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final hubAvailH = math.max(
          0.0,
          constraints.maxHeight - bottomInset - stripTotalHeight,
        );
        final minNeededHeight =
            rowCount * spec.minTileSize + (rowCount - 1) * gap;
        final canFitWithoutScroll = (!spec.isPhonePortrait || rowCount <= 3) &&
            hubAvailH >= minNeededHeight;

        Widget? freqStrip;
        if (coreTiles.isNotEmpty) {
          freqStrip = SizedBox(
            key: const Key('home_frequent_words_strip'),
            height: freqStripHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: coreTiles.length,
              separatorBuilder: (_, __) => SizedBox(width: gap),
              itemBuilder: (_, idx) {
                final tile = coreTiles[idx];
                final style = perTileStyles[tile.tileKey];
                return SizedBox(
                  width: freqTileWidth,
                  child: CommunicatorTileCard(
                    key: Key('home_freq_tile_${tile.tileKey}'),
                    tileKey: tile.tileKey,
                    slug: tile.slug,
                    label: tile.displayLabel(language),
                    imagePath: tile.imagePath,
                    isPlaceholder: tile.placeholderSymbol ||
                        (tile.imagePath?.isEmpty ?? true),
                    showOneTapDot: true,
                    isSelected: selectedKey == tile.tileKey,
                    categoryColorValue: CommunicatorPalette.requestsColor,
                    highContrast: highContrast,
                    labelFontSize: _effectiveTileFontSize(
                      spec.baseLabelFontSize - 1,
                      style?.textSize,
                    ),
                    tileSizeOverride: style?.tileSize,
                    minTouchTarget: spec.minTileSize,
                    editMode: editMode,
                    isFavoriteTile: tile.isFavorite,
                    isEditedTile: editMode && tile.hasOverride,
                    onLongPress: () => onLongPressTile(tile),
                    onActivate: () => onTapTile(
                      tile,
                      selectedKeyOverride: tile.tileKey,
                      intentionOverride: _inferIntentionForTile(tile),
                    ),
                  ),
                );
              },
            ),
          );
        }

        void openDestination(_MainHubDestination dest) {
          ref.read(communicatorSentenceProvider.notifier).clearSelectedKey();
          if (dest.intention != null) {
            ref
                .read(communicationEngineProvider.notifier)
                .selectIntention(dest.intention!);
          }
          ref.read(communicatorNavProvider.notifier).pushRoute(
                CommunicatorRoute(
                  kind: dest.kind,
                  slug: dest.slug,
                  intention: dest.intention,
                  colorValue: dest.colorValue,
                  titlesByLang: dest.titlesByLang,
                ),
              );
        }

        final overrides =
            ref.watch(communicatorTileOverridesProvider).valueOrNull ??
                const <String, TileOverride>{};
        Widget buildRow(int r) {
          final start = r * cols;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int c = 0; c < cols; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(
                  child: (start + c < totalHubCount)
                      ? Builder(
                          builder: (_) {
                            final idx = start + c;
                            if (idx >= visibleDestinations.length) {
                              final folder =
                                  userFolders[idx - visibleDestinations.length];
                              final folderStyle =
                                  perTileStyles['folder_${folder.id}'];
                              return CommunicatorTileCard(
                                key: Key('hub_folder_tile_${folder.id}'),
                                tileKey: 'folder_${folder.id}',
                                slug: 'folder_${folder.id}',
                                label: folder.primaryName(language),
                                imagePath:
                                    folder.iconPath ?? 'symbols/all_core.png',
                                isPlaceholder: false,
                                showOneTapDot: false,
                                categoryColorValue: folder.color,
                                highContrast: highContrast,
                                labelFontSize: _effectiveTileFontSize(
                                  spec.baseLabelFontSize + 1,
                                  folderStyle?.textSize,
                                ),
                                tileSizeOverride: folderStyle?.tileSize,
                                minTouchTarget: spec.minTileSize,
                                editMode: editMode,
                                onLongPress: () => onLongPressFolder(folder),
                                onActivate: () {
                                  ref
                                      .read(
                                          communicatorSentenceProvider.notifier)
                                      .clearSelectedKey();
                                  ref
                                      .read(communicatorNavProvider.notifier)
                                      .pushRoute(
                                        CommunicatorRoute(
                                          kind:
                                              CommunicatorPageKind.folderItems,
                                          slug: 'folder_${folder.id}',
                                          folderId: folder.id,
                                          colorValue: folder.color,
                                          titlesByLang: <String, String>{
                                            'am': folder.nameAm,
                                            'en':
                                                folder.nameEn ?? folder.nameAm,
                                            'om':
                                                folder.nameOm ?? folder.nameAm,
                                            'ti':
                                                folder.nameTi ?? folder.nameAm,
                                          },
                                        ),
                                      );
                                },
                              );
                            }
                            final dest = visibleDestinations[idx];
                            final ov = overrides['home_cat:${dest.slug}'];
                            final isHubHidden =
                                tilePrefs['home_cat:${dest.slug}']?.isHidden ==
                                    true;
                            final effectiveAm =
                                ov != null ? (ov.labelAm ?? '') : dest.am;
                            final effectiveEn =
                                ov != null ? (ov.labelEn ?? '') : dest.en;
                            final effectiveOm =
                                ov != null ? (ov.labelOm ?? '') : dest.om;
                            final effectiveTi =
                                ov != null ? (ov.labelTi ?? '') : dest.ti;
                            final effectiveLabel = switch (language) {
                              'en' => effectiveEn.isNotEmpty
                                  ? effectiveEn
                                  : effectiveAm,
                              'om' => effectiveOm.isNotEmpty
                                  ? effectiveOm
                                  : effectiveAm,
                              'ti' => effectiveTi.isNotEmpty
                                  ? effectiveTi
                                  : effectiveAm,
                              _ => effectiveAm.isNotEmpty
                                  ? effectiveAm
                                  : effectiveEn,
                            };
                            final effectiveImage = ov == null
                                ? dest.symbolPath
                                : (ov.clearImage
                                    ? null
                                    : (ov.imagePath ?? dest.symbolPath));
                            final isPlaceholder = ov?.clearImage == true;
                            final editTile = CommunicatorCategoryTile(
                              slug: dest.slug,
                              en: effectiveEn,
                              am: effectiveAm,
                              om: effectiveOm,
                              ti: effectiveTi,
                              color: dest.colorValue,
                              colorRole: 'hub',
                              imagePath: effectiveImage,
                              placeholderSymbol: isPlaceholder,
                              hasOverride: ov != null,
                            );
                            final tileStyle = perTileStyles['hub_${dest.slug}'];
                            return CommunicatorTileCard(
                              key: Key('hub_tile_${dest.slug}'),
                              tileKey: 'hub_${dest.slug}',
                              slug: dest.slug,
                              label: effectiveLabel,
                              imagePath: effectiveImage,
                              isPlaceholder: isPlaceholder,
                              showOneTapDot: false,
                              categoryColorValue: dest.colorValue,
                              highContrast: highContrast,
                              labelFontSize: _effectiveTileFontSize(
                                spec.baseLabelFontSize + 1,
                                tileStyle?.textSize,
                              ),
                              tileSizeOverride: tileStyle?.tileSize,
                              minTouchTarget: spec.minTileSize,
                              editMode: editMode,
                              isHiddenTile: isHubHidden,
                              isEditedTile: ov != null,
                              editBadgeKey:
                                  Key('edit_category_btn_${dest.slug}'),
                              onEditBadgeTap: editMode
                                  ? () => onEditCategory(editTile)
                                  : null,
                              onActivate: () async {
                                if (dest.slug == 'shared_library') {
                                  final added =
                                      await showSharedLibraryBrowserDialog(
                                    context,
                                    repository: ref.read(repositoryProvider),
                                    language: language,
                                    highContrast: highContrast,
                                  );
                                  if (added == true) {
                                    ref.invalidate(
                                        communicatorCategoryTilesProvider);
                                    ref.invalidate(
                                        communicatorCustomTilesProvider);
                                  }
                                  return;
                                }
                                openDestination(dest);
                              },
                              onLongPress: () => onLongPressHub(editTile),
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
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              key: const Key('communicator_home_grid'),
              children: [
                if (freqStrip != null) ...[
                  freqStrip,
                  SizedBox(height: gap),
                ],
                for (int r = 0; r < rowCount; r++) ...[
                  if (r > 0) SizedBox(height: gap),
                  Expanded(child: buildRow(r)),
                ],
              ],
            ),
          );
        }

        final tileW = (constraints.maxWidth - (cols - 1) * gap) / cols;
        final scrollRowHeight = spec.computeTileHeight(
          tileW,
          availableHeight: hubAvailH,
        );

        return SingleChildScrollView(
          key: const Key('communicator_home_grid'),
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            children: [
              if (freqStrip != null) ...[
                freqStrip,
                SizedBox(height: gap),
              ],
              for (int r = 0; r < rowCount; r++) ...[
                if (r > 0) SizedBox(height: gap),
                SizedBox(
                  height: scrollRowHeight,
                  child: buildRow(r),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildRequestSubHubsGrid({
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required bool highContrast,
  }) {
    final subHubs = <({
      String key,
      String slug,
      String requestMode,
      String imagePath,
      int colorValue,
      Map<String, String> titles,
    })>[
      (
        key: 'request_subhub_want',
        slug: 'request_want',
        requestMode: 'want',
        imagePath: 'symbols/want.png',
        colorValue: CommunicatorPalette.requestsColor,
        titles: const <String, String>{
          'am': 'እፈልጋለሁ',
          'en': 'I want...',
          'om': 'Nan barbaada',
          'ti': 'ይደሊ',
        },
      ),
      (
        key: 'request_subhub_give_me',
        slug: 'request_give_me',
        requestMode: 'give_me',
        imagePath: 'symbols/give_action.png',
        colorValue: 0xFF00838F,
        titles: const <String, String>{
          'am': 'እባክህ ስጠኝ',
          'en': 'Give me...',
          'om': 'Maaloo naaf kenni',
          'ti': 'በጃኻ ሃበኒ',
        },
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
          isRequestsHub: true,
        );

        return GridView.builder(
          key: const Key('request_sub_hubs_grid'),
          itemCount: subHubs.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final hub = subHubs[index];
            final label = hub.titles[language] ?? hub.titles['am']!;
            return CommunicatorTileCard(
              key: Key(hub.key),
              tileKey: hub.key,
              slug: hub.slug,
              label: label,
              imagePath: hub.imagePath,
              isPlaceholder: false,
              showOneTapDot: false,
              categoryColorValue: hub.colorValue,
              highContrast: highContrast,
              labelFontSize: spec.baseLabelFontSize + 1,
              minTouchTarget: spec.minTileSize,
              editMode: false,
              onActivate: () {
                ref.read(communicatorNavProvider.notifier).pushRoute(
                      CommunicatorRoute(
                        kind: CommunicatorPageKind.intentionCategories,
                        slug: hub.slug,
                        intention: CommunicationIntention.request,
                        requestMode: hub.requestMode,
                        colorValue: hub.colorValue,
                        titlesByLang: hub.titles,
                      ),
                    );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildIntentionCategoriesGrid({
    required CommunicationIntention intention,
    String? requestMode,
    required List<Category> categories,
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required String emptyMessage,
    required bool highContrast,
    Future<void> Function(
      Category cat,
      CommunicationIntention intention,
    )? onLongPressCategory,
  }) {
    if (categories.isEmpty) {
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
        final perTileStyles = ref.watch(perTileStylesProvider);
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
          isRequestsHub: true,
        );

        return GridView.builder(
          key: Key('intention_categories_grid_${intention.key}'),
          cacheExtent: 300,
          itemCount: categories.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final cat = categories[index];
            final customIcon = cat.icon?.trim();
            final symPath = (customIcon != null &&
                    (customIcon.startsWith('symbols/') ||
                        customIcon.startsWith('/') ||
                        (customIcon.length >= 3 && customIcon[1] == ':') ||
                        customIcon.startsWith('data:') ||
                        customIcon.startsWith('blob:') ||
                        customIcon.startsWith('https://')))
                ? customIcon
                : _categorySymbolPath(cat.slug);
            final tileStyle = perTileStyles['cat_${intention.key}_${cat.slug}'];
            return CommunicatorTileCard(
              key: Key('category_tile_${cat.slug}'),
              tileKey: 'cat_${intention.key}_${cat.slug}',
              slug: cat.slug,
              label: cat.primaryName(language),
              imagePath: symPath,
              isPlaceholder: false,
              showOneTapDot: false,
              categoryColorValue: cat.color,
              highContrast: highContrast,
              labelFontSize: _effectiveTileFontSize(
                spec.baseLabelFontSize,
                tileStyle?.textSize,
              ),
              tileSizeOverride: tileStyle?.tileSize,
              minTouchTarget: spec.minTileSize,
              editMode: false,
              onLongPress: onLongPressCategory == null
                  ? null
                  : () => onLongPressCategory(cat, intention),
              onActivate: () {
                ref
                    .read(communicationEngineProvider.notifier)
                    .selectCategory(cat.slug);
                ref.read(communicatorNavProvider.notifier).pushRoute(
                      CommunicatorRoute(
                        kind: CommunicatorPageKind.intentionItems,
                        slug: cat.slug,
                        intention: intention,
                        requestMode: requestMode,
                        colorValue: cat.color,
                        titlesByLang: <String, String>{
                          'am': cat.nameAm,
                          'en': cat.nameEn,
                          'om': cat.nameOm ?? cat.nameAm,
                          'ti': cat.nameTi ?? cat.nameAm,
                        },
                      ),
                    );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildHubSubCategoriesGrid({
    required CommunicatorRoute parentRoute,
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required bool highContrast,
    required bool editMode,
  }) {
    final subCats = parentRoute.slug == 'words'
        ? TileRepository.wordsHubSubCategories
        : TileRepository.hubSubCategories;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
          isRequestsHub: true,
        );

        return GridView.builder(
          key: const Key('communicator_hub_subcategories_grid'),
          itemCount: subCats.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final sub = subCats[index];
            return CommunicatorTileCard(
              key: Key('subcat_tile_${sub.slug}'),
              tileKey: 'subcat_${sub.slug}',
              slug: sub.slug,
              label: sub.primaryName(language),
              imagePath: sub.imagePath,
              isPlaceholder:
                  sub.placeholderSymbol || (sub.imagePath?.isEmpty ?? true),
              showOneTapDot: false,
              categoryColorValue: sub.color,
              highContrast: highContrast,
              labelFontSize: spec.baseLabelFontSize,
              minTouchTarget: spec.minTileSize,
              editMode: false,
              onActivate: () {
                final nav = ref.read(communicatorNavProvider.notifier);
                final subTitles = <String, String>{
                  'en': sub.en,
                  'am': sub.am,
                  'om': sub.om,
                  'ti': sub.ti,
                };
                if (parentRoute.slug == 'words') {
                  nav.pushRoute(
                    CommunicatorRoute(
                      kind: CommunicatorPageKind.category,
                      slug: 'word_sub:${sub.slug}',
                      subCategorySlug: sub.slug,
                      colorValue: sub.color,
                      titlesByLang: subTitles,
                    ),
                  );
                } else if (parentRoute.slug == 'phrases') {
                  nav.pushRoute(
                    CommunicatorRoute(
                      kind: CommunicatorPageKind.phrases,
                      slug: 'phrases',
                      subCategorySlug: sub.slug,
                      colorValue: sub.color,
                      titlesByLang: subTitles,
                    ),
                  );
                } else if (parentRoute.slug == 'favorites') {
                  nav.pushRoute(
                    CommunicatorRoute(
                      kind: CommunicatorPageKind.favorites,
                      slug: 'favorites',
                      subCategorySlug: sub.slug,
                      colorValue: sub.color,
                      titlesByLang: subTitles,
                    ),
                  );
                } else {
                  nav.pushRoute(
                    CommunicatorRoute(
                      kind: CommunicatorPageKind.sentenceHub,
                      slug: parentRoute.slug,
                      subCategorySlug: sub.slug,
                      colorValue: sub.color,
                      titlesByLang: subTitles,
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

  Widget _buildWordsGrid({
    required List<CommunicatorCategoryTile> categories,
    required WidgetRef ref,
    required CommunicatorLayoutSpec spec,
    required String language,
    required bool highContrast,
    required bool editMode,
    required Future<void> Function(CommunicatorCategoryTile cat) onEditCategory,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
          isRequestsHub: true,
        );

        return GridView.builder(
          key: const Key('communicator_words_grid'),
          itemCount: categories.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spec.gridSpacing,
            mainAxisSpacing: spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final cat = categories[index];
            return CommunicatorTileCard(
              key: Key('words_tile_${cat.slug}'),
              tileKey: 'words_${cat.slug}',
              slug: cat.slug,
              label: cat.primaryName(language),
              imagePath: cat.imagePath,
              isPlaceholder:
                  cat.placeholderSymbol || (cat.imagePath?.isEmpty ?? true),
              showOneTapDot: false,
              categoryColorValue: cat.color,
              highContrast: highContrast,
              labelFontSize: spec.baseLabelFontSize,
              minTouchTarget: spec.minTileSize,
              editMode: editMode,
              isEditedTile: editMode && cat.hasOverride,
              editBadgeKey: Key('edit_category_btn_${cat.slug}'),
              onEditBadgeTap: editMode ? () => onEditCategory(cat) : null,
              onActivate: () {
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
              },
            );
          },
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
    required bool editMode,
    required Future<void> Function(CommunicatorCategoryTile sub)
        onTapOneTapSubtile,
    required Future<void> Function(CommunicatorCategoryTile sub) onEditSubtile,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = spec.computeRequestsColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * spec.gridSpacing) / cols;
        final tileH = spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
          isRequestsHub: true,
        );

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
              editMode: editMode,
              isEditedTile: editMode && sub.hasOverride,
              editBadgeKey: Key('edit_category_btn_${sub.slug}'),
              onEditBadgeTap: editMode ? () => onEditSubtile(sub) : null,
              onActivate: () {
                if (sub.oneTap) {
                  if (editMode) {
                    onEditSubtile(sub);
                  } else {
                    onTapOneTapSubtile(sub);
                  }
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
    required Future<void> Function(
      CommunicationTile tile, {
      String? selectedKeyOverride,
    }) onTapTile,
    Future<void> Function(CommunicationTile tile)? onToggleFavorite,
    Future<void> Function(CommunicationTile tile)? onLongPressTile,
  }) {
    return _CategoryItemGrid(
      tiles: tiles,
      colorValue: colorValue,
      spec: spec,
      language: language,
      emptyMessage: emptyMessage,
      selectedKey: selectedKey,
      highContrast: highContrast,
      editMode: editMode,
      onTapTile: onTapTile,
      onToggleFavorite: onToggleFavorite,
      onLongPressTile: onLongPressTile,
    );
  }
}

class _CategoryItemGrid extends ConsumerStatefulWidget {
  const _CategoryItemGrid({
    required this.tiles,
    required this.colorValue,
    required this.spec,
    required this.language,
    required this.emptyMessage,
    required this.selectedKey,
    required this.highContrast,
    required this.editMode,
    required this.onTapTile,
    this.onToggleFavorite,
    this.onLongPressTile,
  });

  final List<CommunicationTile> tiles;
  final int colorValue;
  final CommunicatorLayoutSpec spec;
  final String language;
  final String emptyMessage;
  final String? selectedKey;
  final bool highContrast;
  final bool editMode;
  final Future<void> Function(
    CommunicationTile tile, {
    String? selectedKeyOverride,
  }) onTapTile;
  final Future<void> Function(CommunicationTile tile)? onToggleFavorite;
  final Future<void> Function(CommunicationTile tile)? onLongPressTile;

  @override
  ConsumerState<_CategoryItemGrid> createState() => _CategoryItemGridState();
}

class _CategoryItemGridState extends ConsumerState<_CategoryItemGrid> {
  final ScrollController _scrollController = ScrollController();
  String? _lastScrolledKey;
  int _lastCols = 1;
  double _lastRowExtent = 100.0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleScrollToSelected() {
    final targetKey = widget.selectedKey;
    if (targetKey == null) {
      _lastScrolledKey = null;
      return;
    }
    if (targetKey == _lastScrolledKey) return;
    final idx = widget.tiles.indexWhere((t) => t.tileKey == targetKey);
    if (idx < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final cols = _lastCols < 1 ? 1 : _lastCols;
      final row = idx ~/ cols;
      final rawOffset = row * _lastRowExtent - _lastRowExtent * 0.5;
      final maxScroll = _scrollController.position.maxScrollExtent;
      final targetOffset = rawOffset.clamp(0.0, maxScroll);
      _lastScrolledKey = targetKey;
      if ((targetOffset - _scrollController.offset).abs() < 1.0) return;
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tiles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            widget.emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Menbere',
              fontSize: widget.spec.baseLabelFontSize + 2,
              fontWeight: FontWeight.w600,
              color: CommunicatorPalette.mutedText(
                highContrast: widget.highContrast,
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = widget.spec.computeCategoryColumns(constraints.maxWidth);
        final tileW =
            (constraints.maxWidth - (cols - 1) * widget.spec.gridSpacing) /
                cols;
        final tileH = widget.spec.computeTileHeight(
          tileW,
          availableHeight: constraints.maxHeight,
        );
        _lastCols = cols;
        _lastRowExtent = tileH + widget.spec.gridSpacing;
        _scheduleScrollToSelected();
        final perTileStyles = ref.watch(perTileStylesProvider);
        ref.watch(movingTileProvider); // rebuild when a tile is chosen to move

        return GridView.builder(
          key: const Key('communicator_category_grid'),
          controller: _scrollController,
          cacheExtent: 300,
          itemCount: widget.tiles.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: widget.spec.gridSpacing,
            mainAxisSpacing: widget.spec.gridSpacing,
            mainAxisExtent: tileH,
          ),
          itemBuilder: (context, index) {
            final tile = widget.tiles[index];
            final needsTranslation = (tile.isCustom || tile.hasOverride) &&
                tile.needsTranslation(widget.language);
            final noRecording = (tile.isCustom || tile.hasOverride) &&
                !tile.hasRecordingFor(widget.language);
            final tileStyle = perTileStyles[tile.tileKey];
            final card = CommunicatorTileCard(
              key: Key('item_tile_${tile.tileKey}'),
              tileKey: tile.tileKey,
              slug: tile.slug,
              label: tile.displayLabel(widget.language),
              imagePath: tile.imagePath,
              isPlaceholder:
                  tile.placeholderSymbol || (tile.imagePath?.isEmpty ?? true),
              showOneTapDot: true,
              isSelected: widget.selectedKey == tile.tileKey,
              categoryColorValue: widget.colorValue,
              highContrast: widget.highContrast,
              labelFontSize: _effectiveTileFontSize(
                widget.spec.baseLabelFontSize,
                tileStyle?.textSize,
              ),
              tileSizeOverride: tileStyle?.tileSize,
              minTouchTarget: widget.spec.minTileSize,
              editMode: widget.editMode,
              needsTranslationBadge: widget.editMode && needsTranslation,
              noRecordingBadge: widget.editMode && noRecording,
              isHiddenTile: tile.isHidden,
              isFavoriteTile: tile.isFavorite,
              isEditedTile: widget.editMode && tile.hasOverride,
              favoriteButtonKey: Key('fav_btn_${tile.tileKey}'),
              onFavoriteTap: widget.onToggleFavorite == null
                  ? null
                  : () => widget.onToggleFavorite!(tile),
              onLongPress: widget.onLongPressTile != null
                  ? () {
                      ref.read(_activeGridKeysProvider.notifier).state =
                          widget.tiles.map((t) => t.tileKey).toList();
                      widget.onLongPressTile!(tile);
                    }
                  : (widget.editMode ? () => widget.onTapTile(tile) : null),
              onActivate: () async {
                // A tap never swaps tiles. Dragging moves them (see _wrapForDrag).
                if (ref.read(movingTileProvider) != null) {
                  ref.read(movingTileProvider.notifier).state = null;
                  return;
                }
                await widget.onTapTile(tile);
              },
            );
            return _wrapForDrag(tile, card);
          },
        );
      },
    );
  }
}

/// Compact, modern action sheet for caregiver tile editing.
// Drag helpers for _CategoryItemGridState live in the extension below.
extension _TileDragGrid on _CategoryItemGridState {
  /// In edit mode a tile can be dragged and dropped on another tile.
  Widget _wrapForDrag(CommunicationTile tile, Widget card) {
    if (!widget.editMode) return card;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != tile.tileKey,
      onAcceptWithDetails: (d) => _moveTileTo(d.data, tile.tileKey),
      builder: (context, candidates, rejected) {
        final moving = ref.read(movingTileProvider);
        // Only the tile chosen with "Move" can be dragged, and it drags at once.
        if (moving == null || moving.tile.tileKey != tile.tileKey) return card;
        return Draggable<String>(
          data: tile.tileKey,
          onDraggableCanceled: (velocity, offset) {
            ref.read(movingTileProvider.notifier).state = null;
          },
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              width: 120,
              height: 120,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                tile.displayLabel(widget.language),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: card),
          child: card,
        );
      },
    );
  }

  /// Puts [fromKey] where [toKey] is, shifting the other tiles.
  Future<void> _moveTileTo(String fromKey, String toKey) async {
    final moving = ref.read(movingTileProvider);
    ref.read(movingTileProvider.notifier).state = null;
    if (moving == null || moving.tile.tileKey != fromKey) return;
    final next = List<String>.from(moving.orderedKeys)..remove(fromKey);
    final idx = next.indexOf(toKey);
    if (idx < 0) return;
    next.insert(idx, fromKey);
    await ref
        .read(tileRepositoryProvider)
        .reorderCategoryTiles(moving.categorySlug, next);
    ref.invalidate(communicatorCategoryTilesProvider);
    ref.invalidate(communicatorCategoryTilesEditProvider);
    ref.invalidate(communicatorHubSentenceTilesProvider);
  }
}

class _TileEditActionSheet extends StatelessWidget {
  const _TileEditActionSheet({
    required this.label,
    required this.tile,
    required this.allowHide,
    required this.canMoveEarlier,
    required this.canMoveLater,
    required this.highContrast,
  });

  final String label;
  final CommunicationTile tile;
  final bool allowHide;
  final bool canMoveEarlier;
  final bool canMoveLater;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final surfaceColor = highContrast ? const Color(0xFF141414) : Colors.white;
    final borderColor = highContrast ? Colors.white54 : const Color(0xFFE2E8F0);
    final handleColor = highContrast ? Colors.white38 : const Color(0xFFCBD5E1);
    final primaryTextColor =
        highContrast ? Colors.white : const Color(0xFF0F172A);
    final closeBg =
        highContrast ? const Color(0xFF262626) : const Color(0xFFF1F5F9);
    final closeFg = highContrast ? Colors.white : const Color(0xFF475569);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Material(
          color: surfaceColor,
          elevation: highContrast ? 0 : 8,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: borderColor),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: handleColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Menbere',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: primaryTextColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: closeBg,
                        foregroundColor: closeFg,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: Key(
                    tile.isCustom
                        ? 'edit_action_edit_custom'
                        : 'edit_action_edit_tile',
                  ),
                  onPressed: () => Navigator.pop(context, 'edit'),
                  icon: const Icon(Icons.edit_rounded, size: 20),
                  label: Text(
                    tile.isCustom ? 'Edit Word' : 'Edit Tile',
                    style: const TextStyle(
                      fontFamily: 'Menbere',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor:
                        highContrast ? Colors.white : const Color(0xFF1565C0),
                    foregroundColor: highContrast ? Colors.black : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SheetActionButton(
                        key: const Key('edit_action_star'),
                        icon: tile.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        iconColor: tile.isFavorite
                            ? (highContrast
                                ? const Color(0xFFFFD54F)
                                : const Color(0xFFD97706))
                            : null,
                        label: tile.isFavorite ? 'Unstar' : 'Favorite',
                        highContrast: highContrast,
                        onPressed: () => Navigator.pop(context, 'star'),
                      ),
                    ),
                    if (allowHide) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: _SheetActionButton(
                          key: const Key('edit_action_hide'),
                          icon: tile.isHidden
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          label: tile.isHidden ? 'Show' : 'Hide',
                          highContrast: highContrast,
                          onPressed: () => Navigator.pop(context, 'hide'),
                        ),
                      ),
                    ],
                  ],
                ),
                if (canMoveEarlier || canMoveLater) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (canMoveEarlier)
                        Expanded(
                          child: _SheetActionButton(
                            key: const Key('edit_action_move_earlier'),
                            icon: Icons.arrow_back_rounded,
                            label: 'Earlier',
                            highContrast: highContrast,
                            onPressed: () =>
                                Navigator.pop(context, 'move_earlier'),
                          ),
                        ),
                      if (canMoveEarlier && canMoveLater)
                        const SizedBox(width: 10),
                      if (canMoveLater)
                        Expanded(
                          child: _SheetActionButton(
                            key: const Key('edit_action_move_later'),
                            icon: Icons.arrow_forward_rounded,
                            label: 'Later',
                            highContrast: highContrast,
                            onPressed: () =>
                                Navigator.pop(context, 'move_later'),
                          ),
                        ),
                    ],
                  ),
                ],
                if (!tile.isCustom && tile.hasOverride) ...[
                  const SizedBox(height: 10),
                  _SheetActionButton(
                    key: const Key('edit_action_reset_default'),
                    icon: Icons.restart_alt_rounded,
                    label: 'Reset to Default',
                    highContrast: highContrast,
                    onPressed: () => Navigator.pop(context, 'reset'),
                  ),
                ],
                if (tile.isCustom) ...[
                  const SizedBox(height: 10),
                  _SheetActionButton(
                    key: const Key('edit_action_delete_custom'),
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete Word',
                    highContrast: highContrast,
                    destructive: true,
                    onPressed: () => Navigator.pop(context, 'delete'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tonal rounded action button used inside [_TileEditActionSheet].
class _SheetActionButton extends StatelessWidget {
  const _SheetActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.highContrast,
    required this.onPressed,
    this.iconColor,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool highContrast;
  final VoidCallback onPressed;
  final Color? iconColor;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final bg = destructive
        ? (highContrast ? const Color(0xFF3A1212) : const Color(0xFFFEF2F2))
        : (highContrast ? const Color(0xFF242424) : const Color(0xFFF1F5F9));
    final fg = destructive
        ? (highContrast ? const Color(0xFFFF8A80) : const Color(0xFFC62828))
        : (highContrast ? Colors.white : const Color(0xFF1E293B));
    final sideColor = destructive
        ? (highContrast ? const Color(0xFFFF8A80) : const Color(0xFFFECACA))
        : (highContrast ? Colors.white38 : const Color(0xFFE2E8F0));

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: sideColor),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: iconColor ?? fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Menbere',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineSearchView extends ConsumerStatefulWidget {
  const _OfflineSearchView({
    required this.spec,
    required this.strings,
    required this.language,
    required this.highContrast,
    required this.editMode,
    required this.selectedKey,
    required this.favoriteRecords,
    required this.onTapTile,
    required this.onToggleFavorite,
    this.onLongPressTile,
    this.onOpenCategory,
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final String language;
  final bool highContrast;
  final bool editMode;
  final String? selectedKey;
  final Map<String, FavoriteRecord> favoriteRecords;
  final Future<void> Function(CommunicationTile tile) onTapTile;
  final Future<void> Function(CommunicationTile tile) onToggleFavorite;
  final Future<void> Function(CommunicationTile tile)? onLongPressTile;
  final void Function(Category category)? onOpenCategory;

  @override
  ConsumerState<_OfflineSearchView> createState() => _OfflineSearchViewState();
}

class _OfflineSearchViewState extends ConsumerState<_OfflineSearchView> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: ref.read(offlineSearchQueryProvider));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _updateQuery(String v) {
    ref.read(offlineSearchQueryProvider.notifier).state = v;
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final surface = CommunicatorPalette.surfaceBackground(highContrast: hc);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final resultsAsync = ref.watch(offlineSearchResultsProvider);
    final query = ref.watch(offlineSearchQueryProvider);

    return Column(
      key: const Key('offline_search_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('offline_search_input'),
                controller: _ctrl,
                autofocus: true,
                onChanged: _updateQuery,
                style: TextStyle(
                  fontFamily: 'Menbere',
                  fontSize: widget.spec.baseLabelFontSize + 1,
                  color: textColor,
                ),
                decoration: InputDecoration(
                  hintText: widget.strings.searchPrompt,
                  hintStyle: TextStyle(fontFamily: 'Menbere', color: muted),
                  filled: true,
                  fillColor: surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (query.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('offline_search_clear_btn'),
                onPressed: () {
                  _ctrl.clear();
                  _updateQuery('');
                },
                style: OutlinedButton.styleFrom(
                  backgroundColor: surface,
                  foregroundColor: textColor,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  widget.strings.clear,
                  style: TextStyle(
                    fontFamily: 'Menbere',
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: widget.spec.gridSpacing),
        Expanded(
          child: query.trim().isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.strings.searchPrompt,
                          key: const Key('offline_search_prompt_text'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: widget.spec.baseLabelFontSize + 1,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ref
                            .watch(intentionCategoriesProvider(
                                CommunicationIntention.request))
                            .when(
                              loading: () => const SizedBox.shrink(),
                              error: (_, __) => const SizedBox.shrink(),
                              data: (cats) => Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final c in cats)
                                    ActionChip(
                                      key: Key('search_quick_cat_${c.slug}'),
                                      backgroundColor: surface,
                                      label: Text(
                                        c.primaryName(widget.language),
                                        style: TextStyle(
                                          fontFamily: 'Menbere',
                                          fontWeight: FontWeight.w700,
                                          color: textColor,
                                        ),
                                      ),
                                      onPressed: widget.onOpenCategory == null
                                          ? null
                                          : () => widget.onOpenCategory!(c),
                                    ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                )
              : resultsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('$err')),
                  data: (res) {
                    if (res.isEmpty) {
                      return Center(
                        child: Text(
                          widget.strings.searchEmpty,
                          key: const Key('offline_search_empty_text'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Menbere',
                            fontSize: widget.spec.baseLabelFontSize + 1,
                            color: muted,
                          ),
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (res.matchedCategories.isNotEmpty) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final c in res.matchedCategories)
                                ActionChip(
                                  key: Key('search_matched_cat_${c.slug}'),
                                  backgroundColor: surface,
                                  label: Text(
                                    c.primaryName(widget.language),
                                    style: TextStyle(
                                      fontFamily: 'Menbere',
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                  onPressed: widget.onOpenCategory == null
                                      ? null
                                      : () => widget.onOpenCategory!(c),
                                ),
                            ],
                          ),
                          SizedBox(height: widget.spec.gridSpacing * 0.75),
                        ],
                        Expanded(
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              final cols = widget.spec.computeCategoryColumns(
                                constraints.maxWidth,
                              );
                              final tileW = (constraints.maxWidth -
                                      (cols - 1) * widget.spec.gridSpacing) /
                                  cols;
                              final tileH = widget.spec.computeTileHeight(
                                tileW,
                                availableHeight: constraints.maxHeight,
                              );
                              return GridView.builder(
                                key: const Key('offline_search_results_grid'),
                                cacheExtent: 300,
                                itemCount: res.items.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  crossAxisSpacing: widget.spec.gridSpacing,
                                  mainAxisSpacing: widget.spec.gridSpacing,
                                  mainAxisExtent: tileH,
                                ),
                                itemBuilder: (ctx, idx) {
                                  final tile = res.items[idx];
                                  final isFav = widget.favoriteRecords
                                      .containsKey(tile.tileKey);
                                  return CommunicatorTileCard(
                                    key: Key(
                                        'search_result_tile_${tile.tileKey}'),
                                    tileKey: tile.tileKey,
                                    slug: tile.slug,
                                    label: tile.displayLabel(widget.language),
                                    imagePath: tile.imagePath,
                                    isPlaceholder: tile.placeholderSymbol,
                                    showOneTapDot: tile.oneTap,
                                    categoryColorValue:
                                        CommunicatorPalette.neutralColor,
                                    isSelected:
                                        widget.selectedKey == tile.tileKey,
                                    highContrast: hc,
                                    labelFontSize:
                                        widget.spec.baseLabelFontSize,
                                    minTouchTarget: widget.spec.minTileSize,
                                    editMode: false,
                                    isFavoriteTile: isFav,
                                    favoriteButtonKey:
                                        Key('fav_btn_${tile.tileKey}'),
                                    onFavoriteTap: () =>
                                        widget.onToggleFavorite(tile),
                                    onLongPress: widget.onLongPressTile == null
                                        ? null
                                        : () => widget.onLongPressTile!(tile),
                                    onActivate: () => widget.onTapTile(tile),
                                  );
                                },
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
    );
  }
}

/// Minimal, modern single floating search bar overlapping the active page on mobile.
class _MobileOverlappedSearchOverlay extends ConsumerStatefulWidget {
  const _MobileOverlappedSearchOverlay({
    required this.spec,
    required this.strings,
    required this.language,
    required this.highContrast,
    required this.currentRoute,
    required this.selectedKey,
    required this.onClose,
    required this.onTapTile,
  });

  final CommunicatorLayoutSpec spec;
  final CommunicatorStrings strings;
  final String language;
  final bool highContrast;
  final CommunicatorRoute currentRoute;
  final String? selectedKey;
  final VoidCallback onClose;
  final Future<void> Function(CommunicationTile tile) onTapTile;

  @override
  ConsumerState<_MobileOverlappedSearchOverlay> createState() =>
      _MobileOverlappedSearchOverlayState();
}

class _MobileOverlappedSearchOverlayState
    extends ConsumerState<_MobileOverlappedSearchOverlay> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: ref.read(offlineSearchQueryProvider));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _updateQuery(String v) {
    ref.read(offlineSearchQueryProvider.notifier).state = v;
  }

  bool _matchesCurrentRoute(CommunicationTile tile) {
    final route = widget.currentRoute;
    final slug = route.slug;
    if (route.kind == CommunicatorPageKind.home) return false;
    final cat = tile.communicatorCategory.toLowerCase();
    if (slug.isNotEmpty && cat.contains(slug.toLowerCase())) return true;
    final intent = route.intention?.key;
    if (intent != null && cat.contains(intent.toLowerCase())) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final hc = widget.highContrast;
    final surface = hc ? const Color(0xFF141414) : Colors.white;
    final borderColor = hc ? Colors.white70 : const Color(0xFFCBD5E1);
    final textColor = CommunicatorPalette.primaryText(highContrast: hc);
    final muted = CommunicatorPalette.mutedText(highContrast: hc);
    final pillBg = hc ? const Color(0xFF262626) : const Color(0xFFF1F5F9);
    final query = ref.watch(offlineSearchQueryProvider);
    final hasQuery = query.trim().isNotEmpty;
    final resultsAsync = ref.watch(offlineSearchResultsProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDropdownHeight =
            (constraints.maxHeight * 0.62).clamp(140.0, 420.0);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onClose,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.16),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 4,
              child: Column(
                key: const Key('offline_search_view'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: surface,
                    elevation: hc ? 0 : 4,
                    shadowColor: const Color(0x1F0F172A),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                      side: BorderSide(
                        color: hc ? Colors.white : borderColor,
                        width: hc ? 1.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 6,
                        top: 4,
                        bottom: 4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('offline_search_input'),
                              controller: _ctrl,
                              autofocus: true,
                              onChanged: _updateQuery,
                              style: TextStyle(
                                fontFamily: 'Menbere',
                                fontSize: widget.spec.baseLabelFontSize + 1,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                              decoration: InputDecoration(
                                hintText: widget.strings.searchPrompt,
                                hintStyle: TextStyle(
                                  fontFamily: 'Menbere',
                                  fontSize: widget.spec.baseLabelFontSize,
                                  color: muted,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  size: widget.spec.baseLabelFontSize + 6,
                                  color: muted,
                                ),
                                prefixIconConstraints: const BoxConstraints(
                                  minWidth: 0,
                                  minHeight: 0,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                          if (hasQuery)
                            IconButton(
                              key: const Key('offline_search_clear_btn'),
                              tooltip: widget.strings.clear,
                              onPressed: () {
                                _ctrl.clear();
                                _updateQuery('');
                              },
                              icon: Icon(
                                Icons.cancel_rounded,
                                color: muted,
                              ),
                            ),
                          IconButton(
                            key: const Key('inline_search_close_btn'),
                            tooltip: 'Close search',
                            onPressed: widget.onClose,
                            style: IconButton.styleFrom(
                              backgroundColor: pillBg,
                              foregroundColor: textColor,
                              minimumSize: const Size(44, 44),
                              shape: const CircleBorder(),
                            ),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (hasQuery) ...[
                    const SizedBox(height: 6),
                    Material(
                      color: surface,
                      elevation: hc ? 0 : 12,
                      shadowColor: const Color(0x330F172A),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: borderColor,
                          width: hc ? 1.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: maxDropdownHeight),
                        child: resultsAsync.when(
                          loading: () => const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                          error: (err, _) => Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text('$err'),
                          ),
                          data: (res) {
                            final prioritized = List<CommunicationTile>.from(
                              res.items,
                            )..sort((a, b) {
                                final aLocal = _matchesCurrentRoute(a) ? 0 : 1;
                                final bLocal = _matchesCurrentRoute(b) ? 0 : 1;
                                return aLocal.compareTo(bLocal);
                              });
                            if (prioritized.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.all(14),
                                child: Text(
                                  widget.strings.searchEmpty,
                                  key: const Key('offline_search_empty_text'),
                                  style: TextStyle(
                                    fontFamily: 'Menbere',
                                    fontSize: widget.spec.baseLabelFontSize,
                                    color: muted,
                                  ),
                                ),
                              );
                            }
                            return ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              shrinkWrap: true,
                              itemCount: prioritized.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                color: hc
                                    ? Colors.white24
                                    : const Color(0xFFF1F5F9),
                              ),
                              itemBuilder: (_, idx) {
                                final tile = prioritized[idx];
                                final primary =
                                    tile.displayLabel(widget.language);
                                final isSelected =
                                    widget.selectedKey == tile.tileKey;
                                return InkWell(
                                  key: Key(
                                    'search_result_tile_${tile.tileKey}',
                                  ),
                                  onTap: () => widget.onTapTile(tile),
                                  child: Container(
                                    color: isSelected
                                        ? pillBg
                                        : Colors.transparent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 38,
                                          height: 38,
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: pillBg,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: AacSymbol(
                                            path: tile.imagePath,
                                            slug: tile.slug,
                                            size: 30,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            primary,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Menbere',
                                              fontSize: widget
                                                      .spec.baseLabelFontSize +
                                                  0.5,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
