import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../services/bundled_sentences.dart';
import '../services/bundled_sentences_en.dart';
import '../services/bundled_sentences_i18n.dart';
import '../services/media_store.dart' as media_store;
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
    this.hasOverride = false,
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
  final bool hasOverride;

  String primaryName(String language) => switch (language) {
        'en' => en.isNotEmpty ? en : am,
        'om' => om.isNotEmpty ? om : am,
        'ti' => ti.isNotEmpty ? ti : am,
        _ => am.isNotEmpty ? am : en,
      };

  CommunicatorCategoryTile copyWith({
    String? en,
    String? am,
    String? om,
    String? ti,
    String? imagePath,
    bool clearImagePath = false,
    bool? placeholderSymbol,
    bool? hasOverride,
  }) =>
      CommunicatorCategoryTile(
        slug: slug,
        en: en ?? this.en,
        am: am ?? this.am,
        om: om ?? this.om,
        ti: ti ?? this.ti,
        color: color,
        colorRole: colorRole,
        imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
        expectedSymbol: expectedSymbol,
        placeholderSymbol: placeholderSymbol ?? this.placeholderSymbol,
        oneTap: oneTap,
        targetCategory: targetCategory,
        targetTileSlug: targetTileSlug,
        needsNativeReview: needsNativeReview,
        hasOverride: hasOverride ?? this.hasOverride,
      );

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
/// `communicator_category` of a custom word that belongs only to the My Tiles
/// folder or the user-made category it was added in, not to a built-in hub.
const String kOwnPageCategory = 'own_page';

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
    this.hasOverride = false,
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
  final bool hasOverride;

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
    bool? hasOverride,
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
        hasOverride: hasOverride ?? this.hasOverride,
      );
}

class _SeedCommunicatorData {
  const _SeedCommunicatorData({
    required this.homeCategories,
    required this.wordsCategories,
    required this.requestsSubtiles,
    required this.extraTiles,
  });

  final List<CommunicatorCategoryTile> homeCategories;
  final List<CommunicatorCategoryTile> wordsCategories;
  final List<CommunicatorCategoryTile> requestsSubtiles;
  final List<CommunicationTile> extraTiles;
}

class OfflineSearchResult {
  const OfflineSearchResult({
    required this.query,
    required this.items,
    required this.matchedCategories,
  });

  final String query;
  final List<CommunicationTile> items;
  final List<Category> matchedCategories;

  bool get isEmpty => items.isEmpty;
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

  static const Set<String> sentenceHubSlugs = {
    'sent_requests',
    'sent_action_place_requests',
    'sent_questions',
    'sent_pain_help',
    'sent_feelings',
    'sent_likes',
    'sent_observations',
    'sent_past_actions',
    'sent_greetings_responses',
  };

  static const Set<String> hubWithSubCategoriesSlugs = {
    'sent_requests',
    'sent_questions',
    'sent_likes',
    'sent_observations',
    'sent_past_actions',
    'words',
    'phrases',
    'favorites',
  };

  /// Words hub: vocabulary-only subcategories (no sentences, no "All").
  /// Feelings is left out because it has its own home button.
  static const List<CommunicatorCategoryTile> wordsHubSubCategories = [
    CommunicatorCategoryTile(
      slug: 'food_drink',
      en: 'Food & Drink',
      am: 'ምግብ እና መጠጥ',
      om: 'Nyaataa fi Dhugaatii',
      ti: 'መግብን መስተን',
      color: 0xFF2E7D32,
      colorRole: 'green',
      imagePath: 'symbols/injera.png',
    ),
    CommunicatorCategoryTile(
      slug: 'object',
      en: 'Objects',
      am: 'ነገሮች',
      om: 'Meeshaalee',
      ti: 'ኣቕሑት',
      color: 0xFF00838F,
      colorRole: 'aqua',
      imagePath: 'symbols/bag.png',
    ),
    CommunicatorCategoryTile(
      slug: 'people',
      en: 'Family & People',
      am: 'ቤተሰብ እና ሰዎች',
      om: 'Maatii fi Namoota',
      ti: 'ስድራቤትን ሰባትን',
      color: 0xFFC2185B,
      colorRole: 'magenta',
      imagePath: 'symbols/family.png',
    ),
    CommunicatorCategoryTile(
      slug: 'place',
      en: 'Places',
      am: 'ቦታዎች',
      om: 'Bakkaalee',
      ti: 'ቦታታት',
      color: 0xFFE65100,
      colorRole: 'orange',
      imagePath: 'symbols/house.png',
    ),
    CommunicatorCategoryTile(
      slug: 'action',
      en: 'Actions',
      am: 'ተግባራት',
      om: 'Gochaalee',
      ti: 'ተግባራት',
      color: 0xFF2E7D32,
      colorRole: 'green',
      imagePath: 'symbols/run.png',
    ),
    CommunicatorCategoryTile(
      slug: 'animal',
      en: 'Animals',
      am: 'እንስሳት',
      om: 'Bineensota',
      ti: 'እንስሳት',
      color: 0xFFE65100,
      colorRole: 'orange',
      imagePath: 'symbols/dog.png',
    ),
    CommunicatorCategoryTile(
      slug: 'body',
      en: 'Body Parts',
      am: 'የሰውነት ክፍሎች',
      om: 'Qaama',
      ti: 'ኣካላት',
      color: 0xFFC62828,
      colorRole: 'red',
      imagePath: 'symbols/hand.png',
    ),
  ];

  static const List<CommunicatorCategoryTile> hubSubCategories = [
    CommunicatorCategoryTile(
      slug: 'food_drink',
      en: 'Food & Drink',
      am: 'ምግብ እና መጠጥ',
      om: 'Nyaataa fi Dhugaatii',
      ti: 'መግብን መስተን',
      color: 0xFF2E7D32,
      colorRole: 'green',
      imagePath: 'symbols/injera.png',
    ),
    CommunicatorCategoryTile(
      slug: 'object',
      en: 'Objects',
      am: 'ነገሮች',
      om: 'Meeshaalee',
      ti: 'ኣቕሑት',
      color: 0xFF00838F,
      colorRole: 'aqua',
      imagePath: 'symbols/bag.png',
    ),
    CommunicatorCategoryTile(
      slug: 'animal',
      en: 'Animals',
      am: 'እንስሳት',
      om: 'Bineensota',
      ti: 'እንስሳት',
      color: 0xFFE65100,
      colorRole: 'orange',
      imagePath: 'symbols/dog.png',
    ),
    CommunicatorCategoryTile(
      slug: 'people',
      en: 'Family & People',
      am: 'ቤተሰብ እና ሰዎች',
      om: 'Maatii fi Namoota',
      ti: 'ስድራቤትን ሰባትን',
      color: 0xFFC2185B,
      colorRole: 'magenta',
      imagePath: 'symbols/family.png',
    ),
    CommunicatorCategoryTile(
      slug: 'body',
      en: 'Body Parts',
      am: 'የሰውነት ክፍሎች',
      om: 'Qaama',
      ti: 'ኣካላት',
      color: 0xFFC62828,
      colorRole: 'red',
      imagePath: 'symbols/hand.png',
    ),
    CommunicatorCategoryTile(
      slug: 'all',
      en: 'All',
      am: 'ሁሉም',
      om: 'Hunda',
      ti: 'ኩሉ',
      color: 0xFF455A64,
      colorRole: 'neutral',
      imagePath: 'symbols/all_core.png',
    ),
  ];

  /// Classifies a bundled sentence (keyed by Amharic text) into one of the
  /// 9 sentence hubs using its English template.
  static String classifyBundledSentenceCategory(String am) {
    final e = kBundledSentenceEn[am] ?? '';
    final lower = e.toLowerCase();
    if (e.startsWith('Hello') ||
        lower.contains('thank you') ||
        lower.contains('goodbye')) {
      return 'sent_greetings_responses';
    }
    if (e.endsWith('?')) {
      return 'sent_questions';
    }
    if (e.contains('hurts') ||
        e.contains('hurt') ||
        lower.contains('please help me') ||
        e.contains('have pain') ||
        e.contains('in pain') ||
        e.contains('in a lot of pain') ||
        e.contains('have a fever')) {
      return 'sent_pain_help';
    }
    if (e.startsWith('I ate ') ||
        e.startsWith('I drank ') ||
        e.startsWith('I went to ') ||
        e == 'I went home') {
      return 'sent_past_actions';
    }
    if (e.startsWith('I love ') || e.startsWith('I like to ')) {
      return 'sent_likes';
    }
    if (e.startsWith('I saw ') ||
        e.endsWith(' is cute') ||
        e.endsWith(' came')) {
      return 'sent_observations';
    }
    if (e.startsWith("Let's go ") || e.contains('I want to ')) {
      return 'sent_action_place_requests';
    }
    if (e.startsWith('Please give me ') ||
        e.contains('I want ') ||
        e.contains('I need ') ||
        e.contains('I do not want ')) {
      return 'sent_requests';
    }
    if (e.startsWith('I am ') || e.startsWith('I feel ')) {
      return 'sent_feelings';
    }
    return 'sent_observations';
  }

  static const List<String> _responsesPriorityOrder = [
    'home.yes',
    'home.no',
    'greetings.thank_you',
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
    'feelings.pain',
    'feelings.sick',
    'feelings.fever',
    'objects.medicine',
    'feelings.bandage',
    'feelings.injection',
  ];

  static const Set<String> _medicalPainTileKeys = <String>{
    'feelings.pain',
    'feelings.sick',
    'feelings.fever',
    'feelings.bandage',
    'feelings.injection',
  };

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
    final wordsRaw = (commCats['words_grid'] as List<dynamic>?) ?? const [];
    final reqRaw = (commCats['requests_grid'] as List<dynamic>?) ?? const [];
    final extrasRaw =
        (decoded['communicator_tiles'] as List<dynamic>?) ?? const [];

    final homeCategories = homeRaw
        .map((e) => CommunicatorCategoryTile.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    final wordsCategories = wordsRaw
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
      wordsCategories: wordsCategories,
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

    // Reordering or hiding on the Response page saved 'responses' for every tile
    // listed there, including greetings that have since left that page.
    final prefCat = !item.isCustom &&
            commCat == 'greetings' &&
            pref?.communicatorCategory == 'responses'
        ? null
        : pref?.communicatorCategory;
    final effectiveCommCat = (prefCat != null &&
            !item.alsoInCategories.contains(prefCat))
        ? prefCat
        : commCat;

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
      communicatorCategory: effectiveCommCat,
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

  /// Reads all stored per-tile overrides (built-in tiles, category folders,
  /// fixed bottom bar, and bundled phrases).
  Future<Map<String, TileOverride>> getTileOverrides() async {
    final raw = await _repo.getSetting(kCommunicatorTileOverridesSettingKey);
    return TileOverride.decodeMap(raw);
  }

  Future<bool> hasTileOverride(String tileKey) async {
    final overrides = await getTileOverrides();
    return overrides.containsKey(tileKey);
  }

  /// Persists edits to a built-in tile, category folder tile, fixed bar tile,
  /// or bundled phrase without modifying seed JSON assets.
  Future<void> saveTileOverride(String tileKey, CustomWordInput input) async {
    if (!input.hasAnyLabel) {
      throw ArgumentError('At least one language label is required.');
    }
    final overrides = Map<String, TileOverride>.from(await getTileOverrides());
    final previous = overrides[tileKey];
    final cleanImg = input.imagePath?.trim();
    final hasImage = cleanImg != null && cleanImg.isNotEmpty;

    final next = TileOverride(
      tileKey: tileKey,
      labelEn: input.labelEn?.trim().isNotEmpty == true ? input.labelEn!.trim() : null,
      labelAm: input.labelAm?.trim().isNotEmpty == true ? input.labelAm!.trim() : null,
      labelOm: input.labelOm?.trim().isNotEmpty == true ? input.labelOm!.trim() : null,
      labelTi: input.labelTi?.trim().isNotEmpty == true ? input.labelTi!.trim() : null,
      imagePath: hasImage ? cleanImg : null,
      clearImage: !hasImage,
      audioByLang: <String, String>{
        'en': input.audioEn?.trim() ?? '',
        'am': input.audioAm?.trim() ?? '',
        'om': input.audioOm?.trim() ?? '',
        'ti': input.audioTi?.trim() ?? '',
      },
      templateType: input.templateType.trim().isNotEmpty ? input.templateType.trim() : null,
      articleByLang: <String, String>{
        'en': input.articleEn.trim(),
        'am': input.articleAm.trim(),
        'om': input.articleOm.trim(),
        'ti': input.articleTi.trim(),
      },
      isPluralByLang: <String, bool>{
        'en': input.isPluralEn,
        'am': input.isPluralAm,
        'om': input.isPluralOm,
        'ti': input.isPluralTi,
      },
      sentenceOverrideByLang: <String, String>{
        if (input.sentenceOverrideEn?.trim().isNotEmpty == true)
          'en': input.sentenceOverrideEn!.trim(),
        if (input.sentenceOverrideAm?.trim().isNotEmpty == true)
          'am': input.sentenceOverrideAm!.trim(),
        if (input.sentenceOverrideOm?.trim().isNotEmpty == true)
          'om': input.sentenceOverrideOm!.trim(),
        if (input.sentenceOverrideTi?.trim().isNotEmpty == true)
          'ti': input.sentenceOverrideTi!.trim(),
      },
    );

    overrides[tileKey] = next;
    await _repo.saveSetting(
      kCommunicatorTileOverridesSettingKey,
      TileOverride.encodeMap(overrides),
    );

    if (previous != null) {
      final stillReferenced = <String>{
        for (final ov in overrides.values) ...ov.mediaPaths,
      };
      for (final oldPath in previous.mediaPaths) {
        if (!stillReferenced.contains(oldPath)) {
          await media_store.deleteFile(oldPath);
        }
      }
    }
  }

  /// Removes a built-in tile override and restores its original seed values.
  Future<void> resetTileOverride(
    String tileKey, {
    bool deleteMediaFiles = true,
  }) async {
    final overrides = Map<String, TileOverride>.from(await getTileOverrides());
    final removed = overrides.remove(tileKey);
    if (removed == null) return;
    await _repo.saveSetting(
      kCommunicatorTileOverridesSettingKey,
      TileOverride.encodeMap(overrides),
    );
    if (deleteMediaFiles) {
      final stillReferenced = <String>{
        for (final ov in overrides.values) ...ov.mediaPaths,
      };
      for (final oldPath in removed.mediaPaths) {
        if (!stillReferenced.contains(oldPath)) {
          await media_store.deleteFile(oldPath);
        }
      }
    }
  }

  CommunicationTile _applyOverrideToTile(
    CommunicationTile base,
    TileOverride? ov,
  ) {
    if (ov == null || base.isCustom) return base;
    final nextAudio = Map<String, String>.from(base.audioByLang);
    for (final lang in const ['en', 'am', 'om', 'ti']) {
      if (ov.audioByLang.containsKey(lang)) {
        final v = ov.audioByLang[lang]!.trim();
        if (v.isEmpty) {
          nextAudio.remove(lang);
        } else {
          nextAudio[lang] = v;
        }
      }
    }
    final nextTemplate = (ov.templateType?.trim().isNotEmpty ?? false)
        ? ov.templateType!.trim()
        : base.templateType;
    final nextImage = ov.clearImage
        ? null
        : (ov.imagePath ?? base.imagePath);
    final nextPlaceholder = ov.clearImage
        ? true
        : ((ov.imagePath != null && ov.imagePath!.isNotEmpty)
            ? false
            : base.placeholderSymbol);

    return CommunicationTile(
      tileKey: base.tileKey,
      customId: base.customId,
      slug: base.slug,
      // Fall back to the base tile's label for any language the caregiver
      // didn't touch (null in the override), so partial edits don't wipe out
      // the other language labels.
      labelEn: ov.labelEn ?? base.labelEn,
      labelAm: ov.labelAm ?? base.labelAm,
      labelOm: ov.labelOm ?? base.labelOm,
      labelTi: ov.labelTi ?? base.labelTi,
      imagePath: nextImage,
      placeholderSymbol: nextPlaceholder,
      audioByLang: nextAudio,
      communicatorCategory: base.communicatorCategory,
      alsoInCategories: base.alsoInCategories,
      templateType: nextTemplate,
      articleByLang: ov.articleByLang.isNotEmpty
          ? ov.articleByLang
          : base.articleByLang,
      isPluralByLang: ov.isPluralByLang.isNotEmpty
          ? ov.isPluralByLang
          : base.isPluralByLang,
      sentenceOverrideByLang: ov.sentenceOverrideByLang,
      isCustom: base.isCustom,
      isHidden: base.isHidden,
      isFavorite: base.isFavorite,
      position: base.position,
      oneTap: nextTemplate == 'response' ||
          base.communicatorCategory == 'requests_break',
      wordType: base.wordType,
      categoryId: base.categoryId,
      hasOverride: true,
    );
  }

  CommunicatorCategoryTile _applyOverrideToCategoryTile(
    CommunicatorCategoryTile base,
    TileOverride? ov,
  ) {
    if (ov == null) return base;
    return base.copyWith(
      en: ov.labelEn ?? '',
      am: ov.labelAm ?? '',
      om: ov.labelOm ?? '',
      ti: ov.labelTi ?? '',
      imagePath: ov.clearImage ? null : (ov.imagePath ?? base.imagePath),
      clearImagePath: ov.clearImage,
      placeholderSymbol: ov.clearImage
          ? true
          : ((ov.imagePath != null && ov.imagePath!.isNotEmpty)
              ? false
              : base.placeholderSymbol),
      hasOverride: true,
    );
  }

  Future<List<CommunicatorCategoryTile>> getHomeCategories() async {
    final seed = await _loadSeedData();
    final overrides = await getTileOverrides();
    if (overrides.isEmpty) return seed.homeCategories;
    return seed.homeCategories
        .map((cat) => _applyOverrideToCategoryTile(cat, overrides['home_cat:${cat.slug}']))
        .toList(growable: false);
  }

  Future<List<CommunicatorCategoryTile>> getWordsCategories() async {
    final seed = await _loadSeedData();
    final overrides = await getTileOverrides();
    if (overrides.isEmpty) return seed.wordsCategories;
    return seed.wordsCategories
        .map((cat) => _applyOverrideToCategoryTile(cat, overrides['word_cat:${cat.slug}']))
        .toList(growable: false);
  }

  Future<List<CommunicatorCategoryTile>> getRequestsSubtiles() async {
    final seed = await _loadSeedData();
    final overrides = await getTileOverrides();
    if (overrides.isEmpty) return seed.requestsSubtiles;
    return seed.requestsSubtiles.map((sub) {
      TileOverride? ov = overrides['req_sub:${sub.slug}'];
      if (ov == null && sub.oneTap && (sub.targetTileSlug?.isNotEmpty ?? false)) {
        final target = sub.targetTileSlug!;
        ov = overrides[target] ?? overrides['extra:$target'];
      }
      return _applyOverrideToCategoryTile(sub, ov);
    }).toList(growable: false);
  }

  Future<List<CommunicationTile>> getFixedBottomBarTiles() async {
    final overrides = await getTileOverrides();
    final yes = await getTileByKey('home.yes');
    final no = await getTileByKey('home.no');
    final help = await getTileByKey('home.help_me');
    return [
      yes ??
          _applyOverrideToTile(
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
            overrides['home.yes'],
          ),
      no ??
          _applyOverrideToTile(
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
            overrides['home.no'],
          ),
      help ??
          _applyOverrideToTile(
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
            overrides['home.help_me'],
          ),
    ];
  }

  Future<List<CommunicationTile>> _allTiles({bool includeHidden = true}) async {
    final seedFuture = _loadSeedData();
    final itemsFuture = _repo.allItems();
    final favKeysFuture = _repo.getFavoriteKeys();
    final prefsFuture = _repo.getCommunicatorTilePrefs();
    final overridesFuture = getTileOverrides();

    final seed = await seedFuture;
    final items = await itemsFuture;
    final favKeys = (await favKeysFuture).toSet();
    final prefs = await prefsFuture;
    final overrides = await overridesFuture;

    final tiles = <CommunicationTile>[];
    for (final item in items) {
      var t = _tileFromItem(item, favorites: favKeys, prefs: prefs);
      if (!t.isCustom) {
        t = _applyOverrideToTile(t, overrides[t.tileKey]);
      }
      if (includeHidden || !t.isHidden) tiles.add(t);
    }

    for (final extra in seed.extraTiles) {
      final pref = prefs[extra.tileKey];
      var t = extra.copyWith(
        isFavorite: favKeys.contains(extra.tileKey),
        isHidden: pref?.isHidden ?? false,
        position: pref?.customPosition ?? extra.position,
      );
      t = _applyOverrideToTile(t, overrides[t.tileKey]);
      if (includeHidden || !t.isHidden) tiles.add(t);
    }
    return tiles;
  }

  /// Returns all visible vocabulary tiles, custom words, and bundled phrases
  /// with caregiver overrides applied for live search suggestions.
  Future<List<CommunicationTile>> getSearchableTiles({
    bool includeHidden = false,
  }) async {
    final tiles = await _allTiles(includeHidden: includeHidden);
    final phrases = await getBundledPhraseTiles(includeHidden: includeHidden);
    final byKey = <String, CommunicationTile>{};
    for (final t in tiles) {
      byKey[t.tileKey] = t;
    }
    for (final p in phrases) {
      byKey.putIfAbsent(p.tileKey, () => p);
    }
    return byKey.values.toList(growable: false);
  }

  Future<List<CommunicationTile>> getTilesForCategory(
    String categorySlug, {
    bool includeHidden = false,
  }) async {
    final all = await _allTiles(includeHidden: includeHidden);
    final prefs = await _repo.getCommunicatorTilePrefs();

    final elsewhere = categorySlug == 'responses'
        ? await _customKeysOnlyElsewhere(all)
        : const <String>{};
    final matching = all.where((t) {
      if (elsewhere.contains(t.tileKey)) return false;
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
      final aPref = prefs[a.tileKey];
      final bPref = prefs[b.tileKey];
      final aCustomPref = (aPref != null &&
              (aPref.communicatorCategory == null ||
                  aPref.communicatorCategory == categorySlug))
          ? aPref.customPosition
          : null;
      final bCustomPref = (bPref != null &&
              (bPref.communicatorCategory == null ||
                  bPref.communicatorCategory == categorySlug))
          ? bPref.customPosition
          : null;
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

  /// True for a word made with the one-line quick add, which writes the text as
  /// both word and sentence in every language. Older versions saved these under
  /// Response even when added inside a folder or a user-made category.
  static bool _isQuickAddWord(CommunicationTile t) =>
      const ['am', 'en', 'om', 'ti'].every((l) {
        final label = t.labelForExact(l);
        return label != null && label == t.sentenceOverrideFor(l);
      });

  /// Custom words that belong to a folder or a user-made category only, so the
  /// built-in hubs must not list them. A word with no such place left is not
  /// included, so it can always be reached somewhere.
  Future<Set<String>> _customKeysOnlyElsewhere(
    List<CommunicationTile> all,
  ) async {
    final candidates = all
        .where((t) =>
            t.isCustom &&
            (t.communicatorCategory == kOwnPageCategory ||
                (t.communicatorCategory == 'responses' && _isQuickAddWord(t))))
        .toList();
    if (candidates.isEmpty) return const {};

    final inFolder = <String>{
      for (final folder in await _repo.getFolders(includeHidden: true))
        for (final fi in await _repo.getFolderItems(folder.id!)) fi.tileKey,
    };
    final categoryIds = {for (final c in await _repo.categories()) c.id};
    final result = <String>{};
    for (final t in candidates) {
      final hasOwnPlace = inFolder.contains(t.tileKey) ||
          (await _repo.getItemCategoryIds(t.tileKey))
              .any((id) => id != t.categoryId && categoryIds.contains(id));
      if (!hasOwnPlace) continue;
      // Added on the Response page itself: it stays there.
      if (t.communicatorCategory == 'responses' &&
          await _repo.getContextExpression(
                t.tileKey,
                CommunicationIntention.response.key,
              ) !=
              null) {
        continue;
      }
      result.add(t.tileKey);
    }
    return result;
  }

  /// Words of [item] to look for in a sentence. An action is shown as "I sat"
  /// (ተቀመጥኩ), but sentences use "to sit" (መቀመጥ), its first related form.
  static List<String> _phraseWords(Item item) {
    final label = item.labelAm.trim();
    if (item.isCustom || item.wordType != 'verb') return [label];
    final forms = item.relatedForms;
    final first = forms.isEmpty ? '' : (forms.first['am'] ?? '').trim();
    final isInfinitive = first.startsWith('መ') || first.startsWith('ማ');
    return [label, if (isInfinitive && first != label) first];
  }

  static bool _matchesPhraseTopic(
    String topic,
    String sentenceAm,
    List<Item> allItems,
  ) {
    if (topic == 'all') return true;
    if (sentenceHubSlugs.contains(topic)) {
      return classifyBundledSentenceCategory(sentenceAm) == topic;
    }
    if (topic == 'question') {
      return sentenceAm.startsWith('የት') ||
          sentenceAm.startsWith('ምን') ||
          sentenceAm.startsWith('መቼ') ||
          sentenceAm.startsWith('ማን') ||
          sentenceAm.startsWith('ለምን') ||
          sentenceAm.startsWith('እንዴት') ||
          sentenceAm.contains(' የት ');
    }
    if (topic == 'place' && sentenceAm.startsWith('ወደ ')) {
      return true;
    }
    if (topic == 'body' &&
        (sentenceAm.contains('አመመኝ') ||
            sentenceAm.contains('ትኩሳት') ||
            sentenceAm.contains('ህመም') ||
            sentenceAm.contains('መርፌ') ||
            sentenceAm.contains('ፋሻ'))) {
      return true;
    }
    for (final item in allItems) {
      if (item.wordType == topic &&
          _phraseWords(item).any(sentenceAm.contains)) {
        return true;
      }
    }
    return false;
  }

  static final Map<int, Map<String, ({int len, String? path})>>
      _seedPhraseMatchCache = {};

  static String _defaultSymbolForPhrase(
    String sentenceAm,
    List<Item> allItems, {
    Map<String, ({int len, String? path})>? seedCache,
    List<({String label, String sym})>? customCandidates,
  }) {
    String? bestPath;
    int bestLen = 1;
    final cached = seedCache?[sentenceAm];
    if (cached != null) {
      bestLen = cached.len;
      bestPath = cached.path;
      if (customCandidates != null) {
        for (final c in customCandidates) {
          if (c.label.length > bestLen && sentenceAm.contains(c.label)) {
            bestLen = c.label.length;
            bestPath = c.sym;
          }
        }
      }
    } else {
      for (final item in allItems) {
        final sym = item.symbolPath?.trim() ?? item.imagePath?.trim();
        if (sym == null || sym.isEmpty || item.placeholderSymbol) continue;
        for (final label in _phraseWords(item)) {
          if (label.length > bestLen && sentenceAm.contains(label)) {
            bestLen = label.length;
            bestPath = sym;
          }
        }
      }
    }
    if (bestPath != null) return bestPath;
    if (sentenceAm.startsWith('የት') ||
        sentenceAm.startsWith('ምን') ||
        sentenceAm.startsWith('መቼ') ||
        sentenceAm.startsWith('ማን') ||
        sentenceAm.startsWith('ለምን') ||
        sentenceAm.startsWith('እንዴት') ||
        sentenceAm.contains(' የት ')) {
      return 'symbols/how_are_you.png';
    }
    if (sentenceAm.contains('አመመኝ') || sentenceAm.contains('ህመም')) {
      return 'symbols/pain.png';
    }
    if (sentenceAm.startsWith('ወደ ')) {
      return 'symbols/house.png';
    }
    return 'symbols/hello.png';
  }

  static bool matchesPhraseSubCategory(
    String subSlug,
    String sentenceAm,
    List<Item> allItems,
  ) {
    if (subSlug == 'all') return true;
    if (subSlug == 'food_drink') {
      return _matchesPhraseTopic('food', sentenceAm, allItems) ||
          sentenceAm.contains('ምሳ');
    }
    if (subSlug == 'people') {
      return _matchesPhraseTopic('person', sentenceAm, allItems);
    }
    return _matchesPhraseTopic(subSlug, sentenceAm, allItems);
  }

  static bool _matchesWordTileSubCategory(String subSlug, CommunicationTile t) {
    switch (subSlug) {
      case 'all':
        return true;
      case 'food_drink':
        return t.wordType == 'food' ||
            t.communicatorCategory == 'requests_food' ||
            t.communicatorCategory == 'requests_drink' ||
            t.alsoInCategories.contains('requests_food') ||
            t.alsoInCategories.contains('requests_drink');
      case 'object':
        return t.wordType == 'object' ||
            t.communicatorCategory == 'requests_objects' ||
            t.alsoInCategories.contains('requests_objects');
      case 'animal':
        return t.wordType == 'animal' ||
            t.communicatorCategory == 'requests_animals' ||
            t.alsoInCategories.contains('requests_animals');
      case 'people':
        return t.wordType == 'person' ||
            t.communicatorCategory == 'people' ||
            t.alsoInCategories.contains('people');
      case 'body':
        return t.wordType == 'body' ||
            t.communicatorCategory == 'requests_pain' ||
            t.alsoInCategories.contains('requests_pain');
      case 'feeling':
        if (!t.isCustom &&
            (t.communicatorCategory == 'requests_pain' ||
                _medicalPainTileKeys.contains(t.tileKey))) {
          return false;
        }
        return t.wordType == 'feeling' ||
            t.communicatorCategory == 'feelings' ||
            t.alsoInCategories.contains('feelings');
      case 'place':
        return t.wordType == 'place' ||
            t.communicatorCategory == 'places' ||
            t.alsoInCategories.contains('places');
      case 'action':
        return t.wordType == 'verb' ||
            t.communicatorCategory == 'actions' ||
            t.alsoInCategories.contains('actions');
      default:
        return true;
    }
  }

  /// Returns bundled sentence tiles (`phrase_0`..`phrase_N`) with matched default
  /// pictograms, favorite/hidden prefs, and caregiver overrides applied.
  Future<List<CommunicationTile>> getBundledPhraseTiles({
    bool includeHidden = false,
    String topic = 'all',
    String subTopic = 'all',
  }) async {
    final allItems = await _repo.allItems();
    final favKeys = (await _repo.getFavoriteKeys()).toSet();
    final prefs = await _repo.getCommunicatorTilePrefs();
    final overrides = await getTileOverrides();

    final seedItems = <({String label, String sym})>[];
    final customCandidates = <({String label, String sym})>[];
    int seedSignature = 0;
    for (final item in allItems) {
      final label = item.labelAm.trim();
      final sym = item.symbolPath?.trim() ?? item.imagePath?.trim();
      if (label.length <= 1 ||
          sym == null ||
          sym.isEmpty ||
          item.placeholderSymbol) {
        continue;
      }
      if (item.isCustom) {
        customCandidates.add((label: label, sym: sym));
      } else {
        for (final word in _phraseWords(item)) {
          seedItems.add((label: word, sym: sym));
        }
        seedSignature = Object.hash(seedSignature, label, sym);
      }
    }
    final seedCache =
        _seedPhraseMatchCache.putIfAbsent(seedSignature, () {
      seedItems.sort((a, b) => b.label.length.compareTo(a.label.length));
      final map = <String, ({int len, String? path})>{};
      for (final am in kBundledSentenceAudio.keys) {
        String? path;
        int len = 1;
        for (final s in seedItems) {
          if (am.contains(s.label)) {
            path = s.sym;
            len = s.label.length;
            break;
          }
        }
        map[am] = (len: len, path: path);
      }
      return map;
    });

    final tiles = <CommunicationTile>[];
    int idx = 0;
    for (final entry in kBundledSentenceAudio.entries) {
      final am = entry.key;
      // Skip entries without Oromo or Tigrinya text: their labels would fall
      // back to Amharic. Skipping before idx++ keeps existing phrase_N keys stable.
      if (!kBundledSentenceOm.containsKey(am) ||
          !kBundledSentenceTi.containsKey(am)) {
        continue;
      }
      if (_matchesPhraseTopic(topic, am, allItems) &&
          matchesPhraseSubCategory(subTopic, am, allItems)) {
        final key = 'phrase_$idx';
        final rel = entry.value;
        final pref = prefs[key];
        final baseTile = CommunicationTile(
          tileKey: key,
          slug: key,
          labelEn: kBundledSentenceEn[am] ?? am,
          labelAm: am,
          labelOm: kBundledSentenceOm[am] ?? am,
          labelTi: kBundledSentenceTi[am] ?? am,
          imagePath: _defaultSymbolForPhrase(
            am,
            allItems,
            seedCache: seedCache,
            customCandidates: customCandidates,
          ),
          placeholderSymbol: false,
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
          isHidden: pref?.isHidden ?? false,
          isFavorite: favKeys.contains(key),
          position: pref?.customPosition ?? idx,
          oneTap: true,
        );
        final resolved = _applyOverrideToTile(baseTile, overrides[key]);
        if (includeHidden || !resolved.isHidden) {
          tiles.add(resolved);
        }
      }
      idx++;
    }
    return tiles;
  }

  /// Collects all built-in `symbols/...` assets from seed categories and items
  /// so the symbol picker always shows the full built-in pictogram library.
  Future<List<({String path, String slug, String label})>>
      getBuiltInSymbolCatalog(String language) async {
    final seed = await _loadSeedData();
    final items = await _repo.allItems();
    final seen = <String>{};
    final catalog = <({String path, String slug, String label})>[];

    void addCandidate(String? rawPath, String slug, String label) {
      final path = rawPath?.trim();
      if (path != null &&
          path.isNotEmpty &&
          path.startsWith('symbols/') &&
          seen.add(path)) {
        catalog.add((path: path, slug: slug, label: label));
      }
    }

    for (final item in items) {
      if (item.isCustom) continue;
      final label = switch (language) {
        'en' => (item.labelEn?.trim().isNotEmpty ?? false)
            ? item.labelEn!.trim()
            : item.labelAm,
        'om' => (item.labelOm?.trim().isNotEmpty ?? false)
            ? item.labelOm!.trim()
            : item.labelAm,
        'ti' => (item.labelTi?.trim().isNotEmpty ?? false)
            ? item.labelTi!.trim()
            : item.labelAm,
        _ => item.labelAm,
      };
      addCandidate(
        item.symbolPath ?? item.imagePath,
        item.slug ?? 'item_${item.id}',
        label,
      );
    }
    for (final extra in seed.extraTiles) {
      addCandidate(extra.imagePath, extra.slug, extra.displayLabel(language));
    }
    for (final cat in seed.homeCategories) {
      addCandidate(cat.imagePath, cat.slug, cat.primaryName(language));
    }
    for (final cat in seed.wordsCategories) {
      addCandidate(cat.imagePath, cat.slug, cat.primaryName(language));
    }
    for (final sub in seed.requestsSubtiles) {
      addCandidate(sub.imagePath, sub.slug, sub.primaryName(language));
    }
    return catalog;
  }

  /// Returns all items with caregiver overrides applied for predictions and search.
  Future<List<Item>> allItemsWithOverrides() async {
    final items = await _repo.allItems();
    final overrides = await getTileOverrides();
    if (overrides.isEmpty) return items;
    return items.map((item) {
      if (item.isCustom) return item;
      final ov = overrides[canonicalKeyForItem(item)];
      if (ov == null) return item;
      final bareSlug = item.slug != null && item.slug!.contains('.')
          ? item.slug!.split('.').last
          : (item.slug ?? 'seed_${item.id}');
      String? pickAudio(String lang, String? base) {
        if (ov.audioByLang.containsKey(lang)) {
          final v = ov.audioByLang[lang]!.trim();
          return v.isEmpty ? null : v;
        }
        return base ?? 'audio/$lang/$bareSlug.mp3';
      }

      final nextAudioAm = pickAudio('am', item.audioAm ?? item.audioPath);
      final nextAudioEn = pickAudio('en', item.audioEn);
      final nextAudioOm = pickAudio('om', item.audioOm);
      final nextAudioTi = pickAudio('ti', item.audioTi);
      final nextImg = ov.clearImage
          ? null
          : (ov.imagePath ?? item.effectiveImagePath);
      final nextPlaceholder = ov.clearImage
          ? true
          : ((ov.imagePath?.isNotEmpty ?? false) ? false : item.placeholderSymbol);

      return Item(
        id: item.id,
        categoryId: item.categoryId,
        subcategoryId: item.subcategoryId,
        slug: item.slug,
        labelAm: ov.labelAm ?? ov.labelEn ?? ov.labelOm ?? ov.labelTi ?? item.labelAm,
        labelEn: ov.labelEn,
        labelOm: ov.labelOm,
        labelTi: ov.labelTi,
        symbolPath: nextImg,
        audioPath: nextAudioAm ?? nextAudioEn,
        ttsText: item.ttsText,
        wordType: item.wordType,
        grammarRole: item.grammarRole,
        personGender: item.personGender,
        semanticTags: item.semanticTags,
        acceptsTags: item.acceptsTags,
        hasRelated: item.hasRelated,
        relatedJson: item.relatedJson,
        position: item.position,
        isCustom: item.isCustom,
        isQuickAccess: item.isQuickAccess,
        articleEn: ov.articleByLang['en'] ?? item.articleEn,
        articleAm: ov.articleByLang['am'] ?? item.articleAm,
        articleOm: ov.articleByLang['om'] ?? item.articleOm,
        articleTi: ov.articleByLang['ti'] ?? item.articleTi,
        isPluralEn: ov.isPluralByLang['en'] ?? item.isPluralEn,
        isPluralAm: ov.isPluralByLang['am'] ?? item.isPluralAm,
        isPluralOm: ov.isPluralByLang['om'] ?? item.isPluralOm,
        isPluralTi: ov.isPluralByLang['ti'] ?? item.isPluralTi,
        sentenceOverrideEn: ov.sentenceOverrideByLang['en'],
        sentenceOverrideAm: ov.sentenceOverrideByLang['am'],
        sentenceOverrideOm: ov.sentenceOverrideByLang['om'],
        sentenceOverrideTi: ov.sentenceOverrideByLang['ti'],
        audioEn: nextAudioEn,
        audioAm: nextAudioAm,
        audioOm: nextAudioOm,
        audioTi: nextAudioTi,
        imagePath: nextImg,
        communicatorCategory: item.communicatorCategory,
        alsoInCategories: item.alsoInCategories,
        templateType: ov.templateType ?? item.templateType,
        isHidden: item.isHidden,
        placeholderSymbol: nextPlaceholder,
        needsNativeReview: item.needsNativeReview,
      );
    }).toList(growable: false);
  }

  Future<CommunicationTile?> getTileByKey(String tileKey) async {
    if (tileKey.startsWith('phrase_')) {
      final phrases = await getBundledPhraseTiles(includeHidden: true);
      for (final p in phrases) {
        if (p.tileKey == tileKey) return p;
      }
    }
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
    if (favKeys.any((k) => k.startsWith('phrase_'))) {
      final phrases = await getBundledPhraseTiles(includeHidden: includeHidden);
      for (final p in phrases) {
        byKey[p.tileKey] = p;
      }
    }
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

  Future<List<CommunicationTile>> getWordTilesForSubCategory(
    String subSlug, {
    bool includeHidden = false,
    String language = 'am',
  }) async {
    final all = await _allTiles(includeHidden: includeHidden);
    final byKey = <String, CommunicationTile>{};
    for (final t in all) {
      if (_matchesWordTileSubCategory(subSlug, t)) {
        byKey.putIfAbsent(t.tileKey, () => t);
      }
    }
    final result = byKey.values.toList();
    result.sort((a, b) {
      final cmp = a.position.compareTo(b.position);
      return cmp != 0 ? cmp : a.tileKey.compareTo(b.tileKey);
    });
    // "I ate" exists both as a quick word and as an action: list it once.
    final seenVerbs = <String>{};
    result.removeWhere((t) {
      if (t.isCustom || t.wordType != 'verb') return false;
      final label = t.labelForExact(language);
      return label != null && !seenVerbs.add(label);
    });
    return result;
  }

  Future<List<CommunicationTile>> getFavoriteTilesForSubCategory(
    String subSlug, {
    bool includeHidden = false,
  }) async {
    final favs = await getFavoriteTiles(includeHidden: includeHidden);
    if (subSlug == 'all') return favs;
    final allItems = await _repo.allItems();
    return favs.where((t) {
      if (t.tileKey.startsWith('phrase_')) {
        return matchesPhraseSubCategory(subSlug, t.labelAm ?? '', allItems);
      }
      return _matchesWordTileSubCategory(subSlug, t);
    }).toList(growable: false);
  }

  Future<List<CommunicationTile>> getRecentTiles({
    int limit = 24,
    bool includeHidden = false,
  }) async {
    final entries = await _repo.getRecentTileEntries(limit: limit);
    if (entries.isEmpty) return const [];
    final all = await _allTiles(includeHidden: includeHidden);
    final byKey = {for (final t in all) t.tileKey: t};
    if (entries.any((e) => e.tileKey.startsWith('phrase_'))) {
      final phrases = await getBundledPhraseTiles(includeHidden: includeHidden);
      for (final p in phrases) {
        byKey[p.tileKey] = p;
      }
    }
    return [
      for (final entry in entries)
        if (byKey.containsKey(entry.tileKey)) byKey[entry.tileKey]!,
    ];
  }

  Future<bool> toggleFavorite(
    String tileKey, {
    CommunicationIntention? defaultIntention,
  }) =>
      _repo.toggleFavoriteKey(
        tileKey,
        defaultIntention: defaultIntention?.key,
      );

  Future<List<FavoriteRecord>> getFavoriteRecords() =>
      _repo.getFavoriteRecords();

  List<CommunicationIntention> getIntentions() => CommunicationIntention.values;

  Future<List<Category>> getCategoriesForIntention(
    CommunicationIntention intention, {
    bool includeHidden = false,
  }) =>
      _repo.getCategoriesForIntention(
        intention.key,
        includeHidden: includeHidden,
      );

  Future<List<CommunicationTile>> getTilesForIntentionCategory(
    CommunicationIntention intention,
    String categorySlug, {
    bool includeHidden = false,
  }) async {
    final cats = await _repo.categories();
    final targetCat = cats.where((c) => c.slug == categorySlug).firstOrNull;
    if (targetCat == null) return const [];

    final linkedKeys = (await _repo.getTileKeysForCategory(targetCat.id)).toSet();
    final all = await _allTiles(includeHidden: includeHidden);
    final prefMap = await _repo.getCommunicatorTilePrefs();
    final elsewhere = await _customKeysOnlyElsewhere(all);
    final result = <CommunicationTile>[];
    final seen = <String>{};

    for (final tile in all) {
      // categoryId is only a default for these words, not a place they were put.
      if (tile.categoryId == targetCat.id && elsewhere.contains(tile.tileKey)) {
        continue;
      }
      if (categorySlug == 'feelings' &&
          !tile.isCustom &&
          (_medicalPainTileKeys.contains(tile.tileKey) ||
              tile.communicatorCategory == 'requests_pain') &&
          prefMap[tile.tileKey]?.communicatorCategory != 'feelings') {
        continue;
      }

      final matchesPainAlias = categorySlug == 'body' &&
          (tile.communicatorCategory == 'requests_pain' ||
              tile.alsoInCategories.contains('requests_pain') ||
              _medicalPainTileKeys.contains(tile.tileKey) ||
              tile.tileKey == 'objects.medicine');

      final matchesCat = matchesPainAlias ||
          linkedKeys.contains(tile.tileKey) ||
          tile.categoryId == targetCat.id ||
          tile.communicatorCategory == categorySlug ||
          tile.alsoInCategories.contains(categorySlug);
      if (matchesCat && seen.add(tile.tileKey)) {
        result.add(tile);
      }
    }

    final priorityMap = <String, int>{};
    if (categorySlug == 'body') {
      for (int i = 0; i < _painPriorityOrder.length; i++) {
        priorityMap[_painPriorityOrder[i]] = i;
      }
    }

    result.sort((a, b) {
      final prefA = prefMap[a.tileKey];
      final prefB = prefMap[b.tileKey];
      final orderA = (prefA?.communicatorCategory == categorySlug ||
              (categorySlug == 'body' &&
                  prefA?.communicatorCategory == 'requests_pain'))
          ? prefA?.customPosition
          : null;
      final orderB = (prefB?.communicatorCategory == categorySlug ||
              (categorySlug == 'body' &&
                  prefB?.communicatorCategory == 'requests_pain'))
          ? prefB?.customPosition
          : null;
      if (orderA != null || orderB != null) {
        final cmp = (orderA ?? 1000000).compareTo(orderB ?? 1000000);
        if (cmp != 0) return cmp;
      }
      if (a.isCustom != b.isCustom) return a.isCustom ? 1 : -1;
      final pa = priorityMap[a.tileKey];
      final pb = priorityMap[b.tileKey];
      if (pa != null && pb != null) return pa.compareTo(pb);
      if (pa != null) return -1;
      if (pb != null) return 1;
      final cmp = a.position.compareTo(b.position);
      return cmp != 0 ? cmp : a.tileKey.compareTo(b.tileKey);
    });
    return result;
  }

  Future<ContextExpression?> getContextExpressionFor(
    String tileKey,
    CommunicationIntention intention,
  ) =>
      _repo.getContextExpression(tileKey, intention.key);

  Future<List<ContextExpression>> getContextExpressionsForTile(String tileKey) =>
      _repo.getContextExpressions(tileKey);

  Future<List<CommunicationFolder>> getFolders({bool includeHidden = false}) =>
      _repo.getFolders(includeHidden: includeHidden);

  Future<List<CommunicationTile>> getDirectTilesForIntention(
    CommunicationIntention intention, {
    bool includeHidden = false,
  }) async {
    switch (intention) {
      case CommunicationIntention.greeting:
        return getTilesForIntentionCategory(
          CommunicationIntention.greeting,
          'greetings',
          includeHidden: includeHidden,
        );
      case CommunicationIntention.response:
        return getTilesForCategory('responses', includeHidden: includeHidden);
      case CommunicationIntention.request:
      case CommunicationIntention.question:
      case CommunicationIntention.preference:
        return const [];
    }
  }

  Future<List<CommunicationTile>> getTilesForFolder(
    int folderId, {
    bool includeHidden = false,
  }) async {
    final folderItems = await _repo.getFolderItems(folderId);
    if (folderItems.isEmpty) return const [];
    final all = await _allTiles(includeHidden: includeHidden);
    final byKey = <String, CommunicationTile>{
      for (final t in all) t.tileKey: t,
    };
    if (folderItems.any((fi) => fi.tileKey.startsWith('phrase_'))) {
      final phrases = await getBundledPhraseTiles(includeHidden: includeHidden);
      for (final p in phrases) {
        byKey[p.tileKey] = p;
      }
    }
    return [
      for (final fi in folderItems)
        if (byKey.containsKey(fi.tileKey)) byKey[fi.tileKey]!,
    ];
  }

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

  /// Searches SQLite-backed items, Amharic/localized labels, contextual
  /// expressions, and category names completely offline without duplicating items.
  Future<OfflineSearchResult> searchOffline(
    String query, {
    bool includeHidden = false,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) {
      return const OfflineSearchResult(
        query: '',
        items: <CommunicationTile>[],
        matchedCategories: <Category>[],
      );
    }
    final q = clean.toLowerCase();

    final categoriesFuture = _repo.categories();
    final ctxFuture = _repo.searchContextExpressions(clean);
    final tilesFuture = getSearchableTiles(includeHidden: includeHidden);

    final categories = await categoriesFuture;
    final matchedCats = <Category>[];
    final matchedCatIds = <int>{};
    final matchedCatSlugs = <String>{};
    final catLinkedTileKeys = <String>{};

    for (final cat in categories) {
      final matchesCatName = cat.nameAm.toLowerCase().contains(q) ||
          cat.nameEn.toLowerCase().contains(q) ||
          (cat.nameOm?.toLowerCase().contains(q) ?? false) ||
          (cat.nameTi?.toLowerCase().contains(q) ?? false) ||
          cat.slug.toLowerCase().contains(q);
      if (matchesCatName) {
        matchedCats.add(cat);
        matchedCatIds.add(cat.id);
        matchedCatSlugs.add(cat.slug);
      }
    }

    final keyListsFuture = matchedCatIds.isNotEmpty
        ? Future.wait(matchedCatIds.map(_repo.getTileKeysForCategory))
        : Future.value(const <List<String>>[]);

    final keyLists = await keyListsFuture;
    for (final list in keyLists) {
      catLinkedTileKeys.addAll(list);
    }

    final matchedCtx = await ctxFuture;
    final ctxTileKeys = matchedCtx.map((c) => c.tileKey).toSet();

    final all = await tilesFuture;
    final ranked = <(int score, CommunicationTile tile)>[];
    final seen = <String>{};

    for (final tile in all) {
      final am = tile.labelAm?.toLowerCase() ?? '';
      final en = tile.labelEn?.toLowerCase() ?? '';
      final om = tile.labelOm?.toLowerCase() ?? '';
      final ti = tile.labelTi?.toLowerCase() ?? '';
      final slug = tile.slug.toLowerCase();
      final sentAm = tile.sentenceOverrideFor('am')?.toLowerCase() ?? '';
      final sentEn = tile.sentenceOverrideFor('en')?.toLowerCase() ?? '';
      final sentOm = tile.sentenceOverrideFor('om')?.toLowerCase() ?? '';
      final sentTi = tile.sentenceOverrideFor('ti')?.toLowerCase() ?? '';

      int? score;
      if (am == q || en == q || om == q || ti == q) {
        score = 0;
      } else if (am.startsWith(q) ||
          en.startsWith(q) ||
          om.startsWith(q) ||
          ti.startsWith(q)) {
        score = 1;
      } else if (am.contains(q) ||
          en.contains(q) ||
          om.contains(q) ||
          ti.contains(q) ||
          sentAm.contains(q) ||
          sentEn.contains(q) ||
          sentOm.contains(q) ||
          sentTi.contains(q) ||
          slug.contains(q)) {
        score = 2;
      } else if (ctxTileKeys.contains(tile.tileKey)) {
        score = 3;
      } else if (catLinkedTileKeys.contains(tile.tileKey) ||
          matchedCatIds.contains(tile.categoryId) ||
          matchedCatSlugs.contains(tile.communicatorCategory) ||
          tile.alsoInCategories.any(matchedCatSlugs.contains)) {
        score = 4;
      }

      if (score != null && seen.add(tile.tileKey)) {
        ranked.add((score, tile));
      }
    }

    ranked.sort((a, b) {
      final s = a.$1.compareTo(b.$1);
      if (s != 0) return s;
      return a.$2.position.compareTo(b.$2.position);
    });

    return OfflineSearchResult(
      query: clean,
      items: ranked.map((e) => e.$2).toList(growable: false),
      matchedCategories: List<Category>.unmodifiable(matchedCats),
    );
  }
}
