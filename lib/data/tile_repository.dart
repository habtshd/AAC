import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'models.dart';
import 'repository.dart';

/// Fixed category or hub tile displayed on Home or Requests.
class CommunicatorCategoryTile {
  const CommunicatorCategoryTile({
    required this.slug,
    required this.en,
    required this.am,
    required this.om,
    required this.ti,
    required this.color,
    required this.colorRole,
    this.imagePath,
    this.expectedSymbol,
    this.placeholderSymbol = false,
    this.oneTap = false,
    this.targetCategory,
    this.targetTileSlug,
    this.needsNativeReview = false,
  });

  final String slug;
  final String en;
  final String am;
  final String om;
  final String ti;
  final int color;
  final String colorRole;
  final String? imagePath;
  final String? expectedSymbol;
  final bool placeholderSymbol;
  final bool oneTap;
  final String? targetCategory;
  final String? targetTileSlug;
  final bool needsNativeReview;

  String primaryName(String language) => switch (language) {
        'en' => en.isNotEmpty ? en : am,
        'om' => om.isNotEmpty ? om : am,
        'ti' => ti.isNotEmpty ? ti : am,
        _ => am.isNotEmpty ? am : en,
      };

  static int _parseColor(String? hex, {int fallback = 0xFF455A64}) {
    if (hex == null || hex.trim().isEmpty) return fallback;
    final clean = hex.replaceFirst('#', '').trim();
    final parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return fallback;
    return parsed | 0xFF000000;
  }

  factory CommunicatorCategoryTile.fromJson(
    Map<String, dynamic> m, {
    int defaultColor = 0xFF6A1B9A,
  }) =>
      CommunicatorCategoryTile(
        slug: m['slug'] as String,
        en: (m['en'] as String?) ?? '',
        am: (m['am'] as String?) ?? '',
        om: (m['om'] as String?) ?? '',
        ti: (m['ti'] as String?) ?? '',
        color: _parseColor(m['color'] as String?, fallback: defaultColor),
        colorRole: (m['color_role'] as String?) ?? 'neutral',
        imagePath: m['symbol'] as String?,
        expectedSymbol: m['expected_symbol'] as String?,
        placeholderSymbol: m['placeholder_symbol'] == true,
        oneTap: m['one_tap'] == true,
        targetCategory: m['target_category'] as String?,
        targetTileSlug: m['target_tile_slug'] as String?,
        needsNativeReview: m['needs_native_review'] == true,
      );
}

/// Unified communication tile combining seeded, standalone, and custom words.
class CommunicationTile {
  const CommunicationTile({
    required this.tileKey,
    this.customId,
    required this.slug,
    this.labelEn,
    this.labelAm,
    this.labelOm,
    this.labelTi,
    this.imagePath,
    this.placeholderSymbol = false,
    this.audioByLang = const {},
    required this.communicatorCategory,
    this.alsoInCategories = const [],
    required this.templateType,
    this.articleByLang = const {},
    this.isPluralByLang = const {},
    this.sentenceOverrideByLang = const {},
    this.isCustom = false,
    this.isHidden = false,
    this.isFavorite = false,
    this.position = 0,
    this.oneTap = false,
    this.wordType,
    this.categoryId = 1,
  });

  final String tileKey;
  final int? customId;
  final String slug;
  final String? labelEn;
  final String? labelAm;
  final String? labelOm;
  final String? labelTi;
  final String? imagePath;
  final bool placeholderSymbol;
  final Map<String, String> audioByLang;
  final String communicatorCategory;
  final List<String> alsoInCategories;
  final String templateType;
  final Map<String, String> articleByLang;
  final Map<String, bool> isPluralByLang;
  final Map<String, String> sentenceOverrideByLang;
  final bool isCustom;
  final bool isHidden;
  final bool isFavorite;
  final int position;
  final bool oneTap;
  final String? wordType;
  final int categoryId;

  String? labelForExact(String language) => switch (language) {
        'en' => (labelEn?.trim().isNotEmpty ?? false) ? labelEn!.trim() : null,
        'am' => (labelAm?.trim().isNotEmpty ?? false) ? labelAm!.trim() : null,
        'om' => (labelOm?.trim().isNotEmpty ?? false) ? labelOm!.trim() : null,
        'ti' => (labelTi?.trim().isNotEmpty ?? false) ? labelTi!.trim() : null,
        _ => (labelAm?.trim().isNotEmpty ?? false) ? labelAm!.trim() : null,
      };

  /// Returns label in [language] or the first available non-empty language.
  String displayLabel(String language) {
    final exact = labelForExact(language);
    if (exact != null) return exact;
    for (final lang in const ['en', 'am', 'om', 'ti']) {
      final candidate = labelForExact(lang);
      if (candidate != null) return candidate;
    }
    return slug;
  }

  bool needsTranslation(String language) => labelForExact(language) == null;

  String? audioFor(String language) {
    final path = audioByLang[language]?.trim();
    return (path != null && path.isNotEmpty) ? path : null;
  }

  bool hasRecordingFor(String language) => audioFor(language) != null;

  String articleFor(String language) => articleByLang[language] ?? '';

  bool isPluralFor(String language) => isPluralByLang[language] ?? false;

  String? sentenceOverrideFor(String language) {
    final v = sentenceOverrideByLang[language]?.trim();
    return (v != null && v.isNotEmpty) ? v : null;
  }

  Item toItem() => Item(
        id: customId ?? -(tileKey.hashCode.abs() % 900000 + 1),
        categoryId: categoryId,
        slug: slug,
        labelAm: displayLabel('am'),
        labelEn: labelEn,
        labelOm: labelOm,
        labelTi: labelTi,
        symbolPath: imagePath,
        imagePath: imagePath,
        audioPath: audioFor('am') ?? audioFor('en'),
        audioEn: audioFor('en'),
        audioAm: audioFor('am'),
        audioOm: audioFor('om'),
        audioTi: audioFor('ti'),
        wordType: wordType,
        articleEn: articleFor('en'),
        articleAm: articleFor('am'),
        articleOm: articleFor('om'),
        articleTi: articleFor('ti'),
        isPluralEn: isPluralFor('en'),
        isPluralAm: isPluralFor('am'),
        isPluralOm: isPluralFor('om'),
        isPluralTi: isPluralFor('ti'),
        sentenceOverrideEn: sentenceOverrideFor('en'),
        sentenceOverrideAm: sentenceOverrideFor('am'),
        sentenceOverrideOm: sentenceOverrideFor('om'),
        sentenceOverrideTi: sentenceOverrideFor('ti'),
        communicatorCategory: communicatorCategory,
        alsoInCategories: alsoInCategories,
        templateType: templateType,
        position: position,
        isCustom: isCustom,
        isHidden: isHidden,
        placeholderSymbol: placeholderSymbol,
      );

  CommunicationTile copyWith({
    bool? isHidden,
    bool? isFavorite,
    int? position,
  }) =>
      CommunicationTile(
        tileKey: tileKey,
        customId: customId,
        slug: slug,
        labelEn: labelEn,
        labelAm: labelAm,
        labelOm: labelOm,
        labelTi: labelTi,
        imagePath: imagePath,
        placeholderSymbol: placeholderSymbol,
        audioByLang: audioByLang,
        communicatorCategory: communicatorCategory,
        alsoInCategories: alsoInCategories,
        templateType: templateType,
        articleByLang: articleByLang,
        isPluralByLang: isPluralByLang,
        sentenceOverrideByLang: sentenceOverrideByLang,
        isCustom: isCustom,
        isHidden: isHidden ?? this.isHidden,
        isFavorite: isFavorite ?? this.isFavorite,
        position: position ?? this.position,
        oneTap: oneTap,
        wordType: wordType,
        categoryId: categoryId,
      );
}

class _SeedCommunicatorData {
  const _SeedCommunicatorData({
    required this.homeCategories,
    required this.requestsSubtiles,
    required this.extraTiles,
  });

  final List<CommunicatorCategoryTile> homeCategories;
  final List<CommunicatorCategoryTile> requestsSubtiles;
  final List<CommunicationTile> extraTiles;
}

class TileRepository {
  TileRepository({
    required Repository repository,
    AssetBundle? bundle,
  })  : _repo = repository,
        _bundle = bundle;

  final Repository _repo;
  final AssetBundle? _bundle;
  _SeedCommunicatorData? _seedCache;

  static const String _seedPath = 'assets/seed/vocabulary.json';

  static const List<String> _responsesPriorityOrder = [
    'home.yes',
    'home.no',
    'extra:maybe',
    'greetings.thank_you',
    'extra:i_dont_know',
    'home.stop',
    'extra:resp_ok',
    'extra:resp_is',
    'extra:resp_is_not',
    'home.dont_understand',
    'home.more',
    'home.again',
    'home.good',
    'home.bad',
    'home.now_core',
    'home.why',
  ];

  static const List<String> _painPriorityOrder = [
    'extra:general_pain',
    'feelings.pain',
    'feelings.sick',
    'feelings.fever',
    'objects.medicine',
    'feelings.bandage',
    'feelings.injection',
  ];

  static String canonicalKeyForItem(Item item) {
    if (item.isCustom) return 'custom:${item.id}';
    final slug = item.slug?.trim();
    if (slug != null && slug.isNotEmpty) return slug;
    return 'seed:${item.id}';
  }

  /// Pre-loads communicator category and tile metadata into memory.
  Future<void> preload() async {
    await _loadSeedData();
  }

  Future<_SeedCommunicatorData> _loadSeedData() async {
    if (_seedCache != null) return _seedCache!;
    final source = _bundle ?? rootBundle;
    final raw = await source.loadString(_seedPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final commCats =
        (decoded['communicator_categories'] as Map<String, dynamic>?) ??
            const {};

    final homeRaw = (commCats['home_grid'] as List<dynamic>?) ?? const [];
    final reqRaw = (commCats['requests_grid'] as List<dynamic>?) ?? const [];
    final extrasRaw =
        (decoded['communicator_tiles'] as List<dynamic>?) ?? const [];

    final homeCategories = homeRaw
        .map((e) => CommunicatorCategoryTile.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    final requestsSubtiles = reqRaw
        .map(
          (e) => CommunicatorCategoryTile.fromJson(
            e as Map<String, dynamic>,
            defaultColor: 0xFF6A1B9A,
          ),
        )
        .toList(growable: false);

    final extraTiles = <CommunicationTile>[];
    for (int i = 0; i < extrasRaw.length; i++) {
      final m = extrasRaw[i] as Map<String, dynamic>;
      // Skip aliases already represented by one of the 306 seed items.
      if ((m['deduplicate_with'] as String?)?.isNotEmpty == true) continue;
      final slug = m['slug'] as String;
      final ov = m['sentence_override'] as Map<String, dynamic>?;
      final audioByLang = <String, String>{};
      final rawAudioByLang = m['audio_by_lang'] as Map<String, dynamic>?;
      if (rawAudioByLang != null) {
        for (final entry in rawAudioByLang.entries) {
          final v = entry.value?.toString().trim();
          if (v != null && v.isNotEmpty) {
            audioByLang[entry.key] = v;
          }
        }
      }
      final commCat = (m['communicator_category'] as String?) ?? 'responses';
      final tplType = (m['template_type'] as String?) ?? 'response';
      extraTiles.add(
        CommunicationTile(
          tileKey: 'extra:$slug',
          slug: slug,
          labelEn: m['en'] as String?,
          labelAm: m['am'] as String?,
          labelOm: m['om'] as String?,
          labelTi: m['ti'] as String?,
          imagePath: m['symbol'] as String?,
          placeholderSymbol: m['placeholder_symbol'] == true,
          audioByLang: audioByLang,
          communicatorCategory: commCat,
          alsoInCategories: (m['also_in_categories'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList(growable: false) ??
              const [],
          templateType: tplType,
          articleByLang: {
            'en': (m['article'] as String?) ?? '',
            'am': (m['article_am'] as String?) ?? '',
            'om': (m['article_om'] as String?) ?? '',
            'ti': (m['article_ti'] as String?) ?? '',
          },
          isPluralByLang: {
            'en': m['is_plural'] == true,
            'am': m['is_plural_am'] == true,
            'om': m['is_plural_om'] == true,
            'ti': m['is_plural_ti'] == true,
          },
          sentenceOverrideByLang: ov == null
              ? const {}
              : {
                  if (ov['en'] != null) 'en': ov['en'].toString(),
                  if (ov['am'] != null) 'am': ov['am'].toString(),
                  if (ov['om'] != null) 'om': ov['om'].toString(),
                  if (ov['ti'] != null) 'ti': ov['ti'].toString(),
                },
          isCustom: false,
          position: i,
          oneTap: tplType == 'response' || commCat == 'requests_break',
        ),
      );
    }

    _seedCache = _SeedCommunicatorData(
      homeCategories: homeCategories,
      requestsSubtiles: requestsSubtiles,
      extraTiles: extraTiles,
    );
    return _seedCache!;
  }

  CommunicationTile _tileFromItem(
    Item item, {
    required Set<String> favorites,
    required Map<String, CommunicatorTilePref> prefs,
  }) {
    final key = canonicalKeyForItem(item);
    final pref = prefs[key];
    final commCat = (item.communicatorCategory?.isNotEmpty ?? false)
        ? item.communicatorCategory!
        : 'things';
    final tplType = (item.templateType?.isNotEmpty ?? false)
        ? item.templateType!
        : 'request';
    final bareSlug = item.slug != null && item.slug!.contains('.')
        ? item.slug!.split('.').last
        : (item.slug ?? 'custom_${item.id}');

    final audioByLang = <String, String>{};
    for (final lang in const ['en', 'am', 'om', 'ti']) {
      final path = item.audioFor(lang);
      if (path != null && path.isNotEmpty) {
        audioByLang[lang] = path;
      } else if (!item.isCustom) {
        audioByLang[lang] = 'audio/$lang/$bareSlug.mp3';
      }
    }

    final overrides = <String, String>{};
    for (final lang in const ['en', 'am', 'om', 'ti']) {
      final ov = item.sentenceOverrideFor(lang);
      if (ov != null) overrides[lang] = ov;
    }

    return CommunicationTile(
      tileKey: key,
      customId: item.isCustom ? item.id : null,
      slug: item.slug ?? 'custom_${item.id}',
      labelEn: item.labelEn,
      labelAm: item.labelAm,
      labelOm: item.labelOm,
      labelTi: item.labelTi,
      imagePath: item.effectiveImagePath,
      placeholderSymbol: item.placeholderSymbol,
      audioByLang: audioByLang,
      communicatorCategory: pref?.communicatorCategory ?? commCat,
      alsoInCategories: item.alsoInCategories,
      templateType: tplType,
      articleByLang: {
        'en': item.articleEn,
        'am': item.articleAm,
        'om': item.articleOm,
        'ti': item.articleTi,
      },
      isPluralByLang: {
        'en': item.isPluralEn,
        'am': item.isPluralAm,
        'om': item.isPluralOm,
        'ti': item.isPluralTi,
      },
      sentenceOverrideByLang: overrides,
      isCustom: item.isCustom,
      isHidden: pref?.isHidden ?? item.isHidden,
      isFavorite: favorites.contains(key),
      position: pref?.customPosition ?? item.position,
      oneTap: tplType == 'response',
      wordType: item.wordType,
      categoryId: item.categoryId,
    );
  }

  Future<List<CommunicatorCategoryTile>> getHomeCategories() async {
    final seed = await _loadSeedData();
    return seed.homeCategories;
  }

  Future<List<CommunicatorCategoryTile>> getRequestsSubtiles() async {
    final seed = await _loadSeedData();
    return seed.requestsSubtiles;
  }

  Future<List<CommunicationTile>> getFixedBottomBarTiles() async {
    final yes = await getTileByKey('home.yes');
    final no = await getTileByKey('home.no');
    final help = await getTileByKey('home.help_me');
    return [
      yes ??
          const CommunicationTile(
            tileKey: 'home.yes',
            slug: 'yes',
            labelEn: 'Yes',
            labelAm: 'አዎ',
            labelOm: 'Eeyyee',
            labelTi: 'እወ',
            imagePath: 'symbols/yes.png',
            audioByLang: {
              'en': 'audio/en/yes.mp3',
              'am': 'audio/am/yes.mp3',
              'om': 'audio/om/yes.mp3',
              'ti': 'audio/ti/yes.mp3',
            },
            communicatorCategory: 'responses',
            templateType: 'response',
            oneTap: true,
          ),
      no ??
          const CommunicationTile(
            tileKey: 'home.no',
            slug: 'no',
            labelEn: 'No',
            labelAm: 'አይ',
            labelOm: 'Lakki',
            labelTi: 'ኣይፋል',
            imagePath: 'symbols/no.png',
            audioByLang: {
              'en': 'audio/en/no.mp3',
              'am': 'audio/am/no.mp3',
              'om': 'audio/om/no.mp3',
              'ti': 'audio/ti/no.mp3',
            },
            communicatorCategory: 'responses',
            templateType: 'response',
            oneTap: true,
          ),
      help ??
          const CommunicationTile(
            tileKey: 'home.help_me',
            slug: 'help_me',
            labelEn: 'Help',
            labelAm: 'እርዳኝ!',
            labelOm: 'Na gargaaraa!',
            labelTi: 'ሓግዙኒ!',
            imagePath: 'symbols/help_me.png',
            audioByLang: {
              'en': 'audio/en/help_me.mp3',
              'am': 'audio/am/help_me.mp3',
              'om': 'audio/om/help_me.mp3',
              'ti': 'audio/ti/help_me.mp3',
            },
            communicatorCategory: 'requests_help',
            templateType: 'response',
            oneTap: true,
          ),
    ];
  }

  Future<List<CommunicationTile>> _allTiles({bool includeHidden = true}) async {
    final seed = await _loadSeedData();
    final items = await _repo.allItems();
    final favKeys = (await _repo.getFavoriteKeys()).toSet();
    final prefs = await _repo.getCommunicatorTilePrefs();

    final tiles = <CommunicationTile>[];
    for (final item in items) {
      final t = _tileFromItem(item, favorites: favKeys, prefs: prefs);
      if (includeHidden || !t.isHidden) tiles.add(t);
    }

    for (final extra in seed.extraTiles) {
      final pref = prefs[extra.tileKey];
      final t = extra.copyWith(
        isFavorite: favKeys.contains(extra.tileKey),
        isHidden: pref?.isHidden ?? false,
        position: pref?.customPosition ?? extra.position,
      );
      if (includeHidden || !t.isHidden) tiles.add(t);
    }
    return tiles;
  }

  Future<List<CommunicationTile>> getTilesForCategory(
    String categorySlug, {
    bool includeHidden = false,
  }) async {
    final all = await _allTiles(includeHidden: includeHidden);
    final prefs = await _repo.getCommunicatorTilePrefs();

    final matching = all.where((t) {
      return t.communicatorCategory == categorySlug ||
          t.alsoInCategories.contains(categorySlug);
    }).toList();

    final priorityMap = <String, int>{};
    if (categorySlug == 'responses') {
      for (int i = 0; i < _responsesPriorityOrder.length; i++) {
        priorityMap[_responsesPriorityOrder[i]] = i;
      }
    } else if (categorySlug == 'requests_pain') {
      for (int i = 0; i < _painPriorityOrder.length; i++) {
        priorityMap[_painPriorityOrder[i]] = i;
      }
    }

    matching.sort((a, b) {
      final aCustomPref = prefs[a.tileKey]?.customPosition;
      final bCustomPref = prefs[b.tileKey]?.customPosition;
      if (aCustomPref != null && bCustomPref != null) {
        return aCustomPref.compareTo(bCustomPref);
      }

      // Custom words default to the end of the category unless explicitly positioned.
      if (a.isCustom != b.isCustom) {
        return a.isCustom ? 1 : -1;
      }

      final pa = priorityMap[a.tileKey];
      final pb = priorityMap[b.tileKey];
      if (pa != null && pb != null) return pa.compareTo(pb);
      if (pa != null) return -1;
      if (pb != null) return 1;

      if (a.tileKey.startsWith('extra:') != b.tileKey.startsWith('extra:')) {
        return a.tileKey.startsWith('extra:') ? 1 : -1;
      }
      final cmp = a.position.compareTo(b.position);
      if (cmp != 0) return cmp;
      return a.tileKey.compareTo(b.tileKey);
    });

    return matching;
  }

  Future<CommunicationTile?> getTileByKey(String tileKey) async {
    final all = await _allTiles(includeHidden: true);
    for (final t in all) {
      if (t.tileKey == tileKey || t.slug == tileKey) return t;
    }
    return null;
  }

  Future<CommunicationTile?> getTileBySlug(String slug) => getTileByKey(slug);

  Future<List<CommunicationTile>> getFavoriteTiles({
    bool includeHidden = false,
  }) async {
    final favKeys = await _repo.getFavoriteKeys();
    final all = await _allTiles(includeHidden: includeHidden);
    final byKey = {for (final t in all) t.tileKey: t};
    final result = <CommunicationTile>[];
    final seen = <String>{};

    for (final key in favKeys) {
      final tile = byKey[key];
      if (tile != null && seen.add(tile.tileKey)) {
        result.add(tile);
      }
    }
    for (final tile in all) {
      if (tile.isCustom &&
          tile.communicatorCategory == 'favorites' &&
          seen.add(tile.tileKey)) {
        result.add(tile);
      }
    }
    return result;
  }

  Future<List<CommunicationTile>> getRecentTiles({
    int limit = 24,
    bool includeHidden = false,
  }) async {
    final entries = await _repo.getRecentTileEntries(limit: limit);
    if (entries.isEmpty) return const [];
    final all = await _allTiles(includeHidden: includeHidden);
    final byKey = {for (final t in all) t.tileKey: t};
    return [
      for (final entry in entries)
        if (byKey.containsKey(entry.tileKey)) byKey[entry.tileKey]!,
    ];
  }

  Future<bool> toggleFavorite(String tileKey) => _repo.toggleFavoriteKey(tileKey);

  Future<void> setFavoriteOrder(List<String> orderedTileKeys) =>
      _repo.setFavoriteOrder(orderedTileKeys);

  Future<void> recordRecent(String tileKey, {String? spokenText}) =>
      _repo.recordRecentTile(tileKey, spokenText: spokenText);

  Future<void> clearRecents() => _repo.clearRecentTiles();

  Future<int> addCustomWord(CustomWordInput input) =>
      _repo.saveCustomWord(input);

  Future<void> updateCustomWord(int id, CustomWordInput input) async {
    await _repo.saveCustomWord(input, existingId: id);
  }

  Future<void> deleteCustomWord(int id, {bool deleteMediaFiles = true}) =>
      _repo.deleteCustomWord(id, deleteMediaFiles: deleteMediaFiles);

  Future<void> setTileHidden(
    String tileKey,
    bool hidden, {
    String? categorySlug,
  }) =>
      _repo.setTileHidden(
        tileKey,
        hidden,
        communicatorCategory: categorySlug,
      );

  Future<void> reorderCategoryTiles(
    String categorySlug,
    List<String> orderedTileKeys,
  ) =>
      _repo.saveCommunicatorCategoryOrder(categorySlug, orderedTileKeys);
}
