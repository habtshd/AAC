import 'dart:convert';

class Category {
  const Category({
    required this.id,
    required this.slug,
    required this.nameAm,
    required this.nameEn,
    this.nameOm,
    this.nameTi,
    required this.color,
    required this.sortOrder,
    this.icon,
  });

  final int id;
  final String slug;
  final String nameAm;
  final String nameEn;
  final String? nameOm;
  final String? nameTi;
  final int color;
  final int sortOrder;
  final String? icon;

  int get order => sortOrder;

  String primaryName(String language) {
    switch (language) {
      case 'en':
        if (nameEn.trim().isNotEmpty) return nameEn;
        break;
      case 'om':
        if (nameOm != null && nameOm!.trim().isNotEmpty) return nameOm!;
        break;
      case 'ti':
        if (nameTi != null && nameTi!.trim().isNotEmpty) return nameTi!;
        break;
    }
    return nameAm;
  }

  String? secondaryName(String language) {
    final primary = primaryName(language);
    if (language == 'en') {
      return nameAm.trim().isNotEmpty && nameAm != primary ? nameAm : null;
    }
    if (nameEn.trim().isNotEmpty && nameEn != primary) return nameEn;
    if (language != 'am' && nameAm.trim().isNotEmpty && nameAm != primary) {
      return nameAm;
    }
    return null;
  }

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int,
        slug: (m['slug'] as String?) ?? '',
        nameAm: m['name_am'] as String,
        nameEn: (m['name_en'] as String?) ?? '',
        nameOm: m['name_om'] as String?,
        nameTi: m['name_ti'] as String?,
        color: m['color'] as int,
        sortOrder: (m['sort_order'] as int?) ?? 0,
        icon: m['icon'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'slug': slug,
        'name_am': nameAm,
        'name_en': nameEn,
        'name_om': nameOm,
        'name_ti': nameTi,
        'color': color,
        'sort_order': sortOrder,
        'icon': icon,
      };
}

class Subcategory {
  const Subcategory({
    required this.id,
    required this.categoryId,
    required this.slug,
    required this.nameAm,
    this.nameEn,
    this.nameOm,
    this.nameTi,
    this.icon,
    this.sortOrder = 0,
  });

  final int id;
  final int categoryId;
  final String slug;
  final String nameAm;
  final String? nameEn;
  final String? nameOm;
  final String? nameTi;
  final String? icon;
  final int sortOrder;

  int get order => sortOrder;

  String primaryName(String language) {
    switch (language) {
      case 'en':
        if (nameEn != null && nameEn!.trim().isNotEmpty) return nameEn!;
        break;
      case 'om':
        if (nameOm != null && nameOm!.trim().isNotEmpty) return nameOm!;
        break;
      case 'ti':
        if (nameTi != null && nameTi!.trim().isNotEmpty) return nameTi!;
        break;
    }
    return nameAm;
  }

  String? secondaryName(String language) {
    final primary = primaryName(language);
    if (language == 'en') {
      return nameAm.trim().isNotEmpty && nameAm != primary ? nameAm : null;
    }
    final en = nameEn?.trim() ?? '';
    if (en.isNotEmpty && en != primary) return en;
    if (language != 'am' && nameAm.trim().isNotEmpty && nameAm != primary) {
      return nameAm;
    }
    return null;
  }

  factory Subcategory.fromMap(Map<String, Object?> m) => Subcategory(
        id: m['id'] as int,
        categoryId: m['category_id'] as int,
        slug: (m['slug'] as String?) ?? '',
        nameAm: m['name_am'] as String,
        nameEn: m['name_en'] as String?,
        nameOm: m['name_om'] as String?,
        nameTi: m['name_ti'] as String?,
        icon: m['icon'] as String?,
        sortOrder: (m['sort_order'] as int?) ?? 0,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'slug': slug,
        'name_am': nameAm,
        'name_en': nameEn,
        'name_om': nameOm,
        'name_ti': nameTi,
        'icon': icon,
        'sort_order': sortOrder,
      };
}

class Item {
  const Item({
    required this.id,
    required this.categoryId,
    this.subcategoryId,
    this.slug,
    required this.labelAm,
    this.labelEn,
    this.labelOm,
    this.labelTi,
    this.symbolPath,
    this.audioPath,
    this.ttsText,
    this.wordType,
    this.grammarRole,
    this.personGender,
    this.semanticTags = const [],
    this.acceptsTags = const [],
    this.hasRelated = false,
    this.relatedJson,
    this.position = 0,
    this.isCustom = false,
    this.isQuickAccess = false,
    this.articleEn = '',
    this.articleAm = '',
    this.articleOm = '',
    this.articleTi = '',
    this.isPluralEn = false,
    this.isPluralAm = false,
    this.isPluralOm = false,
    this.isPluralTi = false,
    this.sentenceOverrideEn,
    this.sentenceOverrideAm,
    this.sentenceOverrideOm,
    this.sentenceOverrideTi,
    this.audioEn,
    this.audioAm,
    this.audioOm,
    this.audioTi,
    this.imagePath,
    this.communicatorCategory,
    this.alsoInCategories = const [],
    this.templateType,
    this.isHidden = false,
    this.placeholderSymbol = false,
    this.needsNativeReview = false,
  });

  final int id;
  final int categoryId;
  final int? subcategoryId;
  final String? slug;
  final String labelAm;
  final String? labelEn;
  final String? labelOm;
  final String? labelTi;

  /// Relative to assets/ (seeded items) or an absolute file path (custom items).
  final String? symbolPath;
  final String? audioPath;
  final String? ttsText;
  final String? wordType;
  final String? grammarRole;
  final String? personGender;
  final List<String> semanticTags;
  final List<String> acceptsTags;
  final bool hasRelated;
  final String? relatedJson;
  final int position;
  final bool isCustom;
  final bool isQuickAccess;
  final String articleEn;
  final String articleAm;
  final String articleOm;
  final String articleTi;
  final bool isPluralEn;
  final bool isPluralAm;
  final bool isPluralOm;
  final bool isPluralTi;
  final String? sentenceOverrideEn;
  final String? sentenceOverrideAm;
  final String? sentenceOverrideOm;
  final String? sentenceOverrideTi;
  final String? audioEn;
  final String? audioAm;
  final String? audioOm;
  final String? audioTi;
  final String? imagePath;
  final String? communicatorCategory;
  final List<String> alsoInCategories;
  final String? templateType;
  final bool isHidden;
  final bool placeholderSymbol;
  final bool needsNativeReview;

  String? get effectiveImagePath => imagePath ?? symbolPath;
  String? get image => effectiveImagePath;
  String? get audioFile => audioPath;

  String? labelForExact(String language) => switch (language) {
        'en' => (labelEn?.trim().isNotEmpty ?? false) ? labelEn!.trim() : null,
        'om' => (labelOm?.trim().isNotEmpty ?? false) ? labelOm!.trim() : null,
        'ti' => (labelTi?.trim().isNotEmpty ?? false) ? labelTi!.trim() : null,
        _ => labelAm.trim().isNotEmpty ? labelAm.trim() : null,
      };

  /// Returns the label for [language] or the first available non-empty label.
  String displayLabelWithFallback(String language) {
    final exact = labelForExact(language);
    if (exact != null) return exact;
    for (final code in const ['en', 'am', 'om', 'ti']) {
      final candidate = labelForExact(code);
      if (candidate != null) return candidate;
    }
    return '';
  }

  bool needsTranslationFor(String language) => labelForExact(language) == null;

  String articleFor(String language) => switch (language) {
        'en' => articleEn,
        'om' => articleOm,
        'ti' => articleTi,
        _ => articleAm,
      };

  bool isPluralFor(String language) => switch (language) {
        'en' => isPluralEn,
        'om' => isPluralOm,
        'ti' => isPluralTi,
        _ => isPluralAm,
      };

  String? sentenceOverrideFor(String language) {
    final v = switch (language) {
      'en' => sentenceOverrideEn,
      'om' => sentenceOverrideOm,
      'ti' => sentenceOverrideTi,
      _ => sentenceOverrideAm,
    };
    return (v != null && v.trim().isNotEmpty) ? v.trim() : null;
  }

  String? audioFor(String language) {
    final explicit = switch (language) {
      'en' => audioEn,
      'om' => audioOm,
      'ti' => audioTi,
      _ => audioAm ?? audioPath,
    };
    return (explicit != null && explicit.trim().isNotEmpty)
        ? explicit.trim()
        : null;
  }

  String primaryLabel(String language) {
    switch (language) {
      case 'en':
        if (labelEn != null && labelEn!.trim().isNotEmpty) return labelEn!;
        break;
      case 'om':
        if (labelOm != null && labelOm!.trim().isNotEmpty) return labelOm!;
        break;
      case 'ti':
        if (labelTi != null && labelTi!.trim().isNotEmpty) return labelTi!;
        break;
    }
    if (labelAm.trim().isNotEmpty) return labelAm;
    return displayLabelWithFallback(language);
  }

  String? secondaryLabel(String language) {
    final primary = primaryLabel(language);
    if (language == 'en') {
      return labelAm.trim().isNotEmpty && labelAm != primary ? labelAm : null;
    }
    final en = labelEn?.trim() ?? '';
    if (en.isNotEmpty && en != primary) return en;
    if (language != 'am' && labelAm.trim().isNotEmpty && labelAm != primary) {
      return labelAm;
    }
    return null;
  }

  List<Map<String, String>> get relatedForms {
    if (relatedJson == null || relatedJson!.isEmpty) return const [];
    try {
      final decoded = jsonDecode(relatedJson!) as List;
      return decoded.map((e) {
        final m = e as Map;
        return {
          'am': (m['am'] ?? '') as String,
          'en': (m['en'] ?? '') as String,
          'om': (m['om'] ?? '') as String,
          'ti': (m['ti'] ?? '') as String,
        };
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  static List<String> _decodeStringList(Object? raw) {
    if (raw == null) return const [];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((e) => e.toString()).toList();
      } catch (_) {}
    }
    return const [];
  }

  static bool _asBool(Object? raw) =>
      raw == true || raw == 1 || raw == '1' || raw == 'true';

  factory Item.fromMap(Map<String, Object?> m) {
    final rawSymbol = (m['symbol_path'] ?? m['image']) as String?;
    final rawImage = (m['image_path'] as String?) ?? rawSymbol;
    final rawAudio = (m['audio_path'] ?? m['audio_file']) as String?;
    return Item(
      id: m['id'] as int,
      categoryId: m['category_id'] as int,
      subcategoryId: m['subcategory_id'] as int?,
      slug: m['slug'] as String?,
      labelAm: (m['label_am'] as String?) ?? '',
      labelEn: m['label_en'] as String?,
      labelOm: m['label_om'] as String?,
      labelTi: m['label_ti'] as String?,
      symbolPath: rawSymbol,
      audioPath: rawAudio,
      ttsText: m['tts_text'] as String?,
      wordType: m['word_type'] as String?,
      grammarRole: m['grammar_role'] as String?,
      personGender: m['person_gender'] as String?,
      semanticTags: _decodeStringList(m['semantic_tags']),
      acceptsTags: _decodeStringList(m['accepts_tags']),
      hasRelated: _asBool(m['has_related']),
      relatedJson: m['related_json'] as String?,
      position: (m['position'] as int?) ?? ((m['sort_order'] as int?) ?? 0),
      isCustom: _asBool(m['is_custom']),
      isQuickAccess: _asBool(m['is_quick_access']),
      articleEn: (m['article_en'] as String?) ?? (m['article'] as String?) ?? '',
      articleAm: (m['article_am'] as String?) ?? '',
      articleOm: (m['article_om'] as String?) ?? '',
      articleTi: (m['article_ti'] as String?) ?? '',
      isPluralEn: _asBool(m['is_plural_en'] ?? m['is_plural']),
      isPluralAm: _asBool(m['is_plural_am']),
      isPluralOm: _asBool(m['is_plural_om']),
      isPluralTi: _asBool(m['is_plural_ti']),
      sentenceOverrideEn: m['sentence_override_en'] as String?,
      sentenceOverrideAm: m['sentence_override_am'] as String?,
      sentenceOverrideOm: m['sentence_override_om'] as String?,
      sentenceOverrideTi: m['sentence_override_ti'] as String?,
      audioEn: m['audio_en'] as String?,
      audioAm: (m['audio_am'] as String?) ?? rawAudio,
      audioOm: m['audio_om'] as String?,
      audioTi: m['audio_ti'] as String?,
      imagePath: rawImage,
      communicatorCategory: m['communicator_category'] as String?,
      alsoInCategories: _decodeStringList(m['also_in_categories']),
      templateType: m['template_type'] as String?,
      isHidden: _asBool(m['is_hidden']),
      placeholderSymbol: _asBool(m['placeholder_symbol']),
      needsNativeReview: _asBool(m['needs_native_review']),
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'category_id': categoryId,
        'subcategory_id': subcategoryId,
        'slug': slug,
        'label_am': labelAm,
        'label_en': labelEn,
        'label_om': labelOm,
        'label_ti': labelTi,
        'symbol_path': symbolPath,
        'audio_path': audioPath,
        'tts_text': ttsText,
        'word_type': wordType,
        'grammar_role': grammarRole,
        'person_gender': personGender,
        'semantic_tags': semanticTags.isEmpty ? null : jsonEncode(semanticTags),
        'accepts_tags': acceptsTags.isEmpty ? null : jsonEncode(acceptsTags),
        'has_related': hasRelated ? 1 : 0,
        'related_json': relatedJson,
        'position': position,
        'is_custom': isCustom ? 1 : 0,
        'is_quick_access': isQuickAccess ? 1 : 0,
        'article_en': articleEn,
        'article_am': articleAm,
        'article_om': articleOm,
        'article_ti': articleTi,
        'is_plural_en': isPluralEn ? 1 : 0,
        'is_plural_am': isPluralAm ? 1 : 0,
        'is_plural_om': isPluralOm ? 1 : 0,
        'is_plural_ti': isPluralTi ? 1 : 0,
        'sentence_override_en': sentenceOverrideEn,
        'sentence_override_am': sentenceOverrideAm,
        'sentence_override_om': sentenceOverrideOm,
        'sentence_override_ti': sentenceOverrideTi,
        'audio_en': audioEn,
        'audio_am': audioAm,
        'audio_om': audioOm,
        'audio_ti': audioTi,
        'image_path': imagePath ?? symbolPath,
        'communicator_category': communicatorCategory,
        'also_in_categories':
            alsoInCategories.isEmpty ? null : jsonEncode(alsoInCategories),
        'template_type': templateType,
        'is_hidden': isHidden ? 1 : 0,
        'placeholder_symbol': placeholderSymbol ? 1 : 0,
        'needs_native_review': needsNativeReview ? 1 : 0,
      };

  Item copyWith({
    int? id,
    int? categoryId,
    int? subcategoryId,
    String? slug,
    String? labelAm,
    String? labelEn,
    String? labelOm,
    String? labelTi,
    String? symbolPath,
    String? audioPath,
    String? ttsText,
    String? wordType,
    String? grammarRole,
    String? personGender,
    List<String>? semanticTags,
    List<String>? acceptsTags,
    bool? hasRelated,
    String? relatedJson,
    int? position,
    bool? isCustom,
    bool? isQuickAccess,
    String? articleEn,
    String? articleAm,
    String? articleOm,
    String? articleTi,
    bool? isPluralEn,
    bool? isPluralAm,
    bool? isPluralOm,
    bool? isPluralTi,
    String? sentenceOverrideEn,
    String? sentenceOverrideAm,
    String? sentenceOverrideOm,
    String? sentenceOverrideTi,
    String? audioEn,
    String? audioAm,
    String? audioOm,
    String? audioTi,
    String? imagePath,
    String? communicatorCategory,
    List<String>? alsoInCategories,
    String? templateType,
    bool? isHidden,
    bool? placeholderSymbol,
    bool? needsNativeReview,
  }) =>
      Item(
        id: id ?? this.id,
        categoryId: categoryId ?? this.categoryId,
        subcategoryId: subcategoryId ?? this.subcategoryId,
        slug: slug ?? this.slug,
        labelAm: labelAm ?? this.labelAm,
        labelEn: labelEn ?? this.labelEn,
        labelOm: labelOm ?? this.labelOm,
        labelTi: labelTi ?? this.labelTi,
        symbolPath: symbolPath ?? this.symbolPath,
        audioPath: audioPath ?? this.audioPath,
        ttsText: ttsText ?? this.ttsText,
        wordType: wordType ?? this.wordType,
        grammarRole: grammarRole ?? this.grammarRole,
        personGender: personGender ?? this.personGender,
        semanticTags: semanticTags ?? this.semanticTags,
        acceptsTags: acceptsTags ?? this.acceptsTags,
        hasRelated: hasRelated ?? this.hasRelated,
        relatedJson: relatedJson ?? this.relatedJson,
        position: position ?? this.position,
        isCustom: isCustom ?? this.isCustom,
        isQuickAccess: isQuickAccess ?? this.isQuickAccess,
        articleEn: articleEn ?? this.articleEn,
        articleAm: articleAm ?? this.articleAm,
        articleOm: articleOm ?? this.articleOm,
        articleTi: articleTi ?? this.articleTi,
        isPluralEn: isPluralEn ?? this.isPluralEn,
        isPluralAm: isPluralAm ?? this.isPluralAm,
        isPluralOm: isPluralOm ?? this.isPluralOm,
        isPluralTi: isPluralTi ?? this.isPluralTi,
        sentenceOverrideEn: sentenceOverrideEn ?? this.sentenceOverrideEn,
        sentenceOverrideAm: sentenceOverrideAm ?? this.sentenceOverrideAm,
        sentenceOverrideOm: sentenceOverrideOm ?? this.sentenceOverrideOm,
        sentenceOverrideTi: sentenceOverrideTi ?? this.sentenceOverrideTi,
        audioEn: audioEn ?? this.audioEn,
        audioAm: audioAm ?? this.audioAm,
        audioOm: audioOm ?? this.audioOm,
        audioTi: audioTi ?? this.audioTi,
        imagePath: imagePath ?? this.imagePath,
        communicatorCategory:
            communicatorCategory ?? this.communicatorCategory,
        alsoInCategories: alsoInCategories ?? this.alsoInCategories,
        templateType: templateType ?? this.templateType,
        isHidden: isHidden ?? this.isHidden,
        placeholderSymbol: placeholderSymbol ?? this.placeholderSymbol,
        needsNativeReview: needsNativeReview ?? this.needsNativeReview,
      );
}

class CustomWordInput {
  const CustomWordInput({
    this.labelEn,
    this.labelAm,
    this.labelOm,
    this.labelTi,
    this.imagePath,
    this.audioEn,
    this.audioAm,
    this.audioOm,
    this.audioTi,
    required this.communicatorCategory,
    required this.templateType,
    this.articleEn = '',
    this.articleAm = '',
    this.articleOm = '',
    this.articleTi = '',
    this.isPluralEn = false,
    this.isPluralAm = false,
    this.isPluralOm = false,
    this.isPluralTi = false,
    this.sentenceOverrideEn,
    this.sentenceOverrideAm,
    this.sentenceOverrideOm,
    this.sentenceOverrideTi,
    this.isHidden = false,
  });

  final String? labelEn;
  final String? labelAm;
  final String? labelOm;
  final String? labelTi;
  final String? imagePath;
  final String? audioEn;
  final String? audioAm;
  final String? audioOm;
  final String? audioTi;
  final String communicatorCategory;
  final String templateType;
  final String articleEn;
  final String articleAm;
  final String articleOm;
  final String articleTi;
  final bool isPluralEn;
  final bool isPluralAm;
  final bool isPluralOm;
  final bool isPluralTi;
  final String? sentenceOverrideEn;
  final String? sentenceOverrideAm;
  final String? sentenceOverrideOm;
  final String? sentenceOverrideTi;
  final bool isHidden;

  bool get hasAnyLabel =>
      [labelEn, labelAm, labelOm, labelTi]
          .any((s) => s != null && s.trim().isNotEmpty);

  void validate() {
    if (!hasAnyLabel) {
      throw ArgumentError('At least one language label is required.');
    }
    if (communicatorCategory.trim().isEmpty) {
      throw ArgumentError('Category is required.');
    }
    if (templateType.trim().isEmpty) {
      throw ArgumentError('Template type is required.');
    }
  }
}

class RecentTileEntry {
  const RecentTileEntry({
    required this.tileKey,
    this.spokenText,
    this.useCount = 1,
    required this.usedAt,
  });

  final String tileKey;
  final String? spokenText;
  final int useCount;
  final int usedAt;

  factory RecentTileEntry.fromMap(Map<String, Object?> m) => RecentTileEntry(
        tileKey: m['tile_key'] as String,
        spokenText: m['spoken_text'] as String?,
        useCount: (m['use_count'] as int?) ?? 1,
        usedAt: (m['used_at'] as int?) ?? 0,
      );

  Map<String, Object?> toMap() => {
        'tile_key': tileKey,
        'spoken_text': spokenText,
        'use_count': useCount,
        'used_at': usedAt,
      };
}

class CommunicatorTilePref {
  const CommunicatorTilePref({
    required this.tileKey,
    this.communicatorCategory,
    this.customPosition,
    this.isHidden = false,
  });

  final String tileKey;
  final String? communicatorCategory;
  final int? customPosition;
  final bool isHidden;

  factory CommunicatorTilePref.fromMap(Map<String, Object?> m) =>
      CommunicatorTilePref(
        tileKey: m['tile_key'] as String,
        communicatorCategory: m['communicator_category'] as String?,
        customPosition: m['custom_position'] as int?,
        isHidden: (m['is_hidden'] as int?) == 1 || m['is_hidden'] == true,
      );

  Map<String, Object?> toMap() => {
        'tile_key': tileKey,
        'communicator_category': communicatorCategory,
        'custom_position': customPosition,
        'is_hidden': isHidden ? 1 : 0,
      };
}

typedef Tile = Item;

class UserLayout {
  const UserLayout({
    required this.tileId,
    required this.position,
  });

  final int tileId;
  final int position;

  factory UserLayout.fromMap(Map<String, Object?> m) => UserLayout(
        tileId: m['tile_id'] as int,
        position: m['position'] as int,
      );

  Map<String, Object?> toMap() => {
        'tile_id': tileId,
        'position': position,
      };
}

class SavedSentence {
  const SavedSentence({
    required this.id,
    required this.tileIds,
    required this.sentenceText,
    required this.createdAt,
  });

  final int id;
  final List<int> tileIds;
  final String sentenceText;
  final int createdAt;

  factory SavedSentence.fromMap(Map<String, Object?> m) {
    final rawIds = m['tile_ids'] as String;
    List<int> ids;
    try {
      ids = (jsonDecode(rawIds) as List).map((e) => e as int).toList();
    } catch (_) {
      ids = [];
    }
    return SavedSentence(
      id: m['id'] as int,
      tileIds: ids,
      sentenceText: (m['sentence_text'] as String?) ?? '',
      createdAt: (m['created_at'] as int?) ?? 0,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'tile_ids': jsonEncode(tileIds),
        'sentence_text': sentenceText,
        'created_at': createdAt,
      };
}

enum ProfileType {
  child,
  adult,
  olderAdult,
  general,
}

class ProfilePreset {
  const ProfilePreset({
    required this.id,
    required this.type,
    required this.nameAm,
    required this.nameEn,
    required this.descriptionAm,
    required this.descriptionEn,
    required this.defaultGridColumns,
    required this.defaultTextSize,
    required this.defaultHighContrast,
    required this.defaultTouchDelayMs,
    required this.defaultLayoutMode,
    required this.iconName,
  });

  final String id;
  final ProfileType type;
  final String nameAm;
  final String nameEn;
  final String descriptionAm;
  final String descriptionEn;
  final int defaultGridColumns;
  final int defaultTextSize;
  final bool defaultHighContrast;
  final int defaultTouchDelayMs;
  final String defaultLayoutMode;
  final String iconName;

  static const List<ProfilePreset> allPresets = [
    ProfilePreset(
      id: 'general',
      type: ProfileType.general,
      nameAm: 'አጠቃላይ (General)',
      nameEn: 'General',
      descriptionAm: 'ለሁሉም ተጠቃሚ የሚሆን አጠቃላይ የAAC ሰሌዳ',
      descriptionEn: 'Balanced vocabulary and standard grid for all communicators',
      defaultGridColumns: 5,
      defaultTextSize: 0,
      defaultHighContrast: false,
      defaultTouchDelayMs: 0,
      defaultLayoutMode: 'advanced',
      iconName: 'grid_view',
    ),
    ProfilePreset(
      id: 'child',
      type: ProfileType.child,
      nameAm: 'ልጅ (Child)',
      nameEn: 'Child',
      descriptionAm: 'ለትንሽ ልጆች የደስታና ቀላል ተገቢነት የተዘጋጀ ሰሌዳ',
      descriptionEn: 'Play, school, and simplified large tiles for children',
      defaultGridColumns: 4,
      defaultTextSize: 1,
      defaultHighContrast: false,
      defaultTouchDelayMs: 0,
      defaultLayoutMode: 'basic',
      iconName: 'child_care',
    ),
    ProfilePreset(
      id: 'adult',
      type: ProfileType.adult,
      nameAm: 'አዋቂ (Adult)',
      nameEn: 'Adult',
      descriptionAm: 'ለአዋቂ ተማሪዎች የተዘጋጀ ሳነር ሰሌዳ',
      descriptionEn: 'Complete vocabulary for daily living, work, and community',
      defaultGridColumns: 5,
      defaultTextSize: 0,
      defaultHighContrast: false,
      defaultTouchDelayMs: 0,
      defaultLayoutMode: 'advanced',
      iconName: 'person',
    ),
    ProfilePreset(
      id: 'older_adult',
      type: ProfileType.olderAdult,
      nameAm: 'አረጋዊ (Older Adult)',
      nameEn: 'Older Adult',
      descriptionAm: 'ለበሰሉ ተጠቃሚዎች ቀላል እና ስነልቦና የተዘጋጀ ሰሌዳ',
      descriptionEn: 'Large text, health priorities, and simplified high-contrast view',
      defaultGridColumns: 3,
      defaultTextSize: 2,
      defaultHighContrast: false,
      defaultTouchDelayMs: 0,
      defaultLayoutMode: 'basic',
      iconName: 'elderly',
    ),
  ];

  static ProfilePreset fromId(String id) {
    return allPresets.firstWhere(
      (p) => p.id == id,
      orElse: () => allPresets.first,
    );
  }
}

class AppSettings {
  const AppSettings({
    this.gridColumns = 5,
    this.touchDelayMs = 0,
    this.clipGapMs = 80,
    this.highContrast = false,
    this.textSize = 0,
    this.editMode = false,
    this.layoutMode = 'advanced',
    this.activeProfile = 'general',
    this.hasCompletedOnboarding = true,
    this.playEmergencyAlertTone = true,
    this.orientationPreference = 'auto',
    this.keepScreenAwake = false,
    this.animateSymbols = true,
    this.language = 'am',
    this.showPredictionStrip = false,
    this.showFavoritesOnHome = true,
    this.showAmharicKeyboard = false,
    this.voiceGender = 'female',
  });

  final int gridColumns;

  /// 0 = select on tap. Above 0 = hold for this many ms to select.
  final int touchDelayMs;

  /// Pause between clips in milliseconds (default 80, range 0 to 500).
  final int clipGapMs;

  /// High contrast mode (black background, strong borders).
  final bool highContrast;

  /// Text size: 0 = Normal, 1 = Large, 2 = Extra Large.
  final int textSize;

  /// Caregiver edit mode toggle (drag, reposition, organize tiles).
  final bool editMode;

  /// Layout mode: 'basic' (fewer larger tiles) or 'advanced' (more smaller tiles).
  final String layoutMode;

  /// Active profile preset ID ('general', 'child', 'adult', 'older_adult').
  final String activeProfile;

  /// Whether the initial first-run onboarding has been completed or skipped.
  final bool hasCompletedOnboarding;

  /// Whether to play a recognizable alert tone before speaking the emergency phrase.
  final bool playEmergencyAlertTone;

  /// Orientation preference: 'auto' (automatic/sensor), 'portrait', or 'landscape'.
  final String orientationPreference;

  /// Whether to keep the screen awake while using the AAC application.
  final bool keepScreenAwake;

  /// Whether to animate verb/action symbols on tap and in the sentence bar.
  final bool? animateSymbols;

  /// Active display and speech language: 'am' (Amharic), 'en' (English),
  /// 'om' (Afan Oromo), or 'ti' (Tigrigna).
  /// Nullable for hot-reload compatibility with pre-existing AppSettings instances.
  final String? language;

  /// Optional prediction strip toggle in Settings (OFF by default).
  final bool showPredictionStrip;

  /// Whether the row of favorite tiles is shown at the top of Home.
  final bool showFavoritesOnHome;

  /// Optional in-app Amharic / Ethiopic keyboard toggle in Settings (OFF by default).
  final bool showAmharicKeyboard;

  /// 'female' (the current clips) or 'male' (`<name>_male` clips when present).
  final String voiceGender;

  static const Set<String> supportedLanguages = {'am', 'en', 'om', 'ti'};

  String get resolvedLanguage =>
      supportedLanguages.contains(language) ? language! : 'am';

  AppSettings copyWith({
    int? gridColumns,
    int? touchDelayMs,
    int? clipGapMs,
    bool? highContrast,
    int? textSize,
    bool? editMode,
    String? layoutMode,
    String? activeProfile,
    bool? hasCompletedOnboarding,
    bool? playEmergencyAlertTone,
    String? orientationPreference,
    bool? keepScreenAwake,
    bool? animateSymbols,
    String? language,
    bool? showPredictionStrip,
    bool? showFavoritesOnHome,
    bool? showAmharicKeyboard,
    String? voiceGender,
  }) =>
      AppSettings(
        gridColumns: gridColumns ?? this.gridColumns,
        touchDelayMs: touchDelayMs ?? this.touchDelayMs,
        clipGapMs: clipGapMs ?? this.clipGapMs,
        highContrast: highContrast ?? this.highContrast,
        textSize: textSize ?? this.textSize,
        editMode: editMode ?? this.editMode,
        layoutMode: layoutMode ?? this.layoutMode,
        activeProfile: activeProfile ?? this.activeProfile,
        hasCompletedOnboarding:
            hasCompletedOnboarding ?? this.hasCompletedOnboarding,
        playEmergencyAlertTone:
            playEmergencyAlertTone ?? this.playEmergencyAlertTone,
        orientationPreference:
            orientationPreference ?? this.orientationPreference,
        keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
        animateSymbols: animateSymbols ?? this.animateSymbols,
        language: language ?? this.language,
        showPredictionStrip: showPredictionStrip ?? this.showPredictionStrip,
        showFavoritesOnHome: showFavoritesOnHome ?? this.showFavoritesOnHome,
        showAmharicKeyboard: showAmharicKeyboard ?? this.showAmharicKeyboard,
        voiceGender: voiceGender ?? this.voiceGender,
      );
}

/// Settings table key storing caregiver customizations for built-in tiles,
/// category folder tiles, fixed bottom-bar buttons, and bundled phrases.
const String kCommunicatorTileOverridesSettingKey =
    'communicator_tile_overrides_v1';

/// Per-tile caregiver overrides for built-in tiles, category tiles, fixed bar
/// tiles, and bundled phrases, persisted locally without altering seed assets.
class TileOverride {
  const TileOverride({
    required this.tileKey,
    this.labelEn,
    this.labelAm,
    this.labelOm,
    this.labelTi,
    this.imagePath,
    this.clearImage = false,
    this.audioByLang = const <String, String>{},
    this.templateType,
    this.articleByLang = const <String, String>{},
    this.isPluralByLang = const <String, bool>{},
    this.sentenceOverrideByLang = const <String, String>{},
  });

  final String tileKey;
  final String? labelEn;
  final String? labelAm;
  final String? labelOm;
  final String? labelTi;
  final String? imagePath;
  final bool clearImage;
  final Map<String, String> audioByLang;
  final String? templateType;
  final Map<String, String> articleByLang;
  final Map<String, bool> isPluralByLang;
  final Map<String, String> sentenceOverrideByLang;

  Iterable<String> get mediaPaths sync* {
    final img = imagePath?.trim();
    if (img != null && img.isNotEmpty) yield img;
    for (final v in audioByLang.values) {
      final clean = v.trim();
      if (clean.isNotEmpty) yield clean;
    }
  }

  TileOverride copyWithRemappedPaths(String? Function(String?) remap) {
    final nextImage = imagePath == null ? null : remap(imagePath);
    final nextAudio = <String, String>{};
    for (final entry in audioByLang.entries) {
      final val = entry.value.trim();
      nextAudio[entry.key] = val.isEmpty ? '' : (remap(val) ?? val);
    }
    return TileOverride(
      tileKey: tileKey,
      labelEn: labelEn,
      labelAm: labelAm,
      labelOm: labelOm,
      labelTi: labelTi,
      imagePath: nextImage,
      clearImage: clearImage,
      audioByLang: nextAudio,
      templateType: templateType,
      articleByLang: articleByLang,
      isPluralByLang: isPluralByLang,
      sentenceOverrideByLang: sentenceOverrideByLang,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (labelEn != null) 'en': labelEn,
        if (labelAm != null) 'am': labelAm,
        if (labelOm != null) 'om': labelOm,
        if (labelTi != null) 'ti': labelTi,
        if (imagePath != null) 'image_path': imagePath,
        if (clearImage) 'clear_image': true,
        if (audioByLang.isNotEmpty) 'audio_by_lang': audioByLang,
        if (templateType != null) 'template_type': templateType,
        if (articleByLang.isNotEmpty) 'article_by_lang': articleByLang,
        if (isPluralByLang.isNotEmpty) 'is_plural_by_lang': isPluralByLang,
        if (sentenceOverrideByLang.isNotEmpty)
          'sentence_override_by_lang': sentenceOverrideByLang,
      };

  factory TileOverride.fromJson(String tileKey, Map<String, dynamic> m) {
    String? optStr(Object? raw) {
      if (raw == null) return null;
      final s = raw.toString().trim();
      return s.isEmpty ? null : s;
    }

    final audio = <String, String>{};
    if (m['audio_by_lang'] is Map) {
      for (final entry in (m['audio_by_lang'] as Map).entries) {
        audio[entry.key.toString()] = (entry.value ?? '').toString().trim();
      }
    }

    final articles = <String, String>{};
    if (m['article_by_lang'] is Map) {
      for (final entry in (m['article_by_lang'] as Map).entries) {
        articles[entry.key.toString()] = (entry.value ?? '').toString().trim();
      }
    }

    final plurals = <String, bool>{};
    if (m['is_plural_by_lang'] is Map) {
      for (final entry in (m['is_plural_by_lang'] as Map).entries) {
        final v = entry.value;
        plurals[entry.key.toString()] =
            v == true || v == 1 || v == '1' || v == 'true';
      }
    }

    final overrides = <String, String>{};
    if (m['sentence_override_by_lang'] is Map) {
      for (final entry
          in (m['sentence_override_by_lang'] as Map).entries) {
        final v = (entry.value ?? '').toString().trim();
        if (v.isNotEmpty) {
          overrides[entry.key.toString()] = v;
        }
      }
    }

    final clearImg = m['clear_image'] == true || m['clear_image'] == 1;
    final img = clearImg ? null : optStr(m['image_path']);
    return TileOverride(
      tileKey: tileKey,
      labelEn: optStr(m['en']),
      labelAm: optStr(m['am']),
      labelOm: optStr(m['om']),
      labelTi: optStr(m['ti']),
      imagePath: img,
      clearImage: clearImg,
      audioByLang: audio,
      templateType: optStr(m['template_type']),
      articleByLang: articles,
      isPluralByLang: plurals,
      sentenceOverrideByLang: overrides,
    );
  }

  static Map<String, TileOverride> decodeMap(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) {
      return <String, TileOverride>{};
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return <String, TileOverride>{};
      final result = <String, TileOverride>{};
      for (final entry in decoded.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is Map) {
          result[key] = TileOverride.fromJson(
            key,
            Map<String, dynamic>.from(value),
          );
        }
      }
      return result;
    } catch (_) {
      return <String, TileOverride>{};
    }
  }

  static String encodeMap(Map<String, TileOverride> map) => jsonEncode(<String, dynamic>{
        for (final entry in map.entries) entry.key: entry.value.toJson(),
      });
}

/// The five top-level communication intentions in the upgraded AAC workflow.
enum CommunicationIntention {
  greeting,
  response,
  request,
  question,
  preference;

  String get key => name;

  static const List<String> validKeys = <String>[
    'greeting',
    'response',
    'request',
    'question',
    'preference',
  ];

  static CommunicationIntention? tryParse(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase();
    for (final value in CommunicationIntention.values) {
      if (value.name == clean) return value;
    }
    return null;
  }
}

/// Maps a [CommunicationIntention] to a [Category] with order and visibility.
class IntentionCategory {
  const IntentionCategory({
    required this.intention,
    required this.categoryId,
    this.sortOrder = 0,
    this.isVisible = true,
  });

  final String intention;
  final int categoryId;
  final int sortOrder;
  final bool isVisible;

  factory IntentionCategory.fromMap(Map<String, Object?> m) => IntentionCategory(
        intention: m['intention'] as String,
        categoryId: (m['category_id'] as num).toInt(),
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
        isVisible: (m['is_visible'] as num?) != 0 && m['is_visible'] != false,
      );

  Map<String, Object?> toMap() => {
        'intention': intention,
        'category_id': categoryId,
        'sort_order': sortOrder,
        'is_visible': isVisible ? 1 : 0,
      };
}

/// Optional per-intention expression and audio overrides for a canonical item.
class ContextExpression {
  const ContextExpression({
    required this.tileKey,
    required this.intention,
    this.textAm,
    this.textEn,
    this.textOm,
    this.textTi,
    this.audioAm,
    this.audioEn,
    this.audioOm,
    this.audioTi,
    this.isCustomOverride = false,
  });

  final String tileKey;
  final String intention;
  final String? textAm;
  final String? textEn;
  final String? textOm;
  final String? textTi;
  final String? audioAm;
  final String? audioEn;
  final String? audioOm;
  final String? audioTi;
  final bool isCustomOverride;

  String? textFor(String language) {
    final raw = switch (language) {
      'en' => textEn,
      'om' => textOm,
      'ti' => textTi,
      _ => textAm,
    };
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  String? audioFor(String language) {
    final raw = switch (language) {
      'en' => audioEn,
      'om' => audioOm,
      'ti' => audioTi,
      _ => audioAm,
    };
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  void validate() {
    if (tileKey.trim().isEmpty) {
      throw ArgumentError('tileKey must not be empty.');
    }
    if (CommunicationIntention.tryParse(intention) == null) {
      throw ArgumentError('Invalid communication intention: $intention');
    }
  }

  factory ContextExpression.fromMap(Map<String, Object?> m) => ContextExpression(
        tileKey: m['tile_key'] as String,
        intention: m['intention'] as String,
        textAm: m['text_am'] as String?,
        textEn: m['text_en'] as String?,
        textOm: m['text_om'] as String?,
        textTi: m['text_ti'] as String?,
        audioAm: m['audio_am'] as String?,
        audioEn: m['audio_en'] as String?,
        audioOm: m['audio_om'] as String?,
        audioTi: m['audio_ti'] as String?,
        isCustomOverride:
            m['is_custom_override'] == 1 || m['is_custom_override'] == true,
      );

  Map<String, Object?> toMap() => {
        'tile_key': tileKey,
        'intention': intention,
        'text_am': textAm,
        'text_en': textEn,
        'text_om': textOm,
        'text_ti': textTi,
        'audio_am': audioAm,
        'audio_en': audioEn,
        'audio_om': audioOm,
        'audio_ti': audioTi,
        'is_custom_override': isCustomOverride ? 1 : 0,
      };
}

/// Caregiver-created flat folder organizing reusable communication tiles.
class CommunicationFolder {
  const CommunicationFolder({
    this.id,
    required this.nameAm,
    this.nameEn,
    this.nameOm,
    this.nameTi,
    this.iconPath,
    this.intention,
    this.color = 0xFF455A64,
    this.sortOrder = 0,
    this.isVisible = true,
    required this.createdAt,
  });

  final int? id;
  final String nameAm;
  final String? nameEn;
  final String? nameOm;
  final String? nameTi;
  final String? iconPath;
  final String? intention;
  final int color;
  final int sortOrder;
  final bool isVisible;
  final int createdAt;

  String primaryName(String language) {
    final candidate = switch (language) {
      'en' => nameEn,
      'om' => nameOm,
      'ti' => nameTi,
      _ => nameAm,
    };
    if (candidate != null && candidate.trim().isNotEmpty) {
      return candidate.trim();
    }
    return nameAm.trim();
  }

  void validate() {
    if (nameAm.trim().isEmpty) {
      throw ArgumentError('Folder Amharic name (nameAm) must not be empty.');
    }
    if (intention != null && CommunicationIntention.tryParse(intention) == null) {
      throw ArgumentError('Invalid folder intention: $intention');
    }
  }

  CommunicationFolder copyWith({
    int? id,
    String? nameAm,
    String? nameEn,
    String? nameOm,
    String? nameTi,
    String? iconPath,
    String? intention,
    int? color,
    int? sortOrder,
    bool? isVisible,
    int? createdAt,
  }) =>
      CommunicationFolder(
        id: id ?? this.id,
        nameAm: nameAm ?? this.nameAm,
        nameEn: nameEn ?? this.nameEn,
        nameOm: nameOm ?? this.nameOm,
        nameTi: nameTi ?? this.nameTi,
        iconPath: iconPath ?? this.iconPath,
        intention: intention ?? this.intention,
        color: color ?? this.color,
        sortOrder: sortOrder ?? this.sortOrder,
        isVisible: isVisible ?? this.isVisible,
        createdAt: createdAt ?? this.createdAt,
      );

  factory CommunicationFolder.fromMap(Map<String, Object?> m) =>
      CommunicationFolder(
        id: (m['id'] as num?)?.toInt(),
        nameAm: (m['name_am'] as String?) ?? '',
        nameEn: m['name_en'] as String?,
        nameOm: m['name_om'] as String?,
        nameTi: m['name_ti'] as String?,
        iconPath: m['icon_path'] as String?,
        intention: m['intention'] as String?,
        color: (m['color'] as num?)?.toInt() ?? 0xFF455A64,
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
        isVisible: (m['is_visible'] as num?) != 0 && m['is_visible'] != false,
        createdAt: (m['created_at'] as num?)?.toInt() ?? 0,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name_am': nameAm,
        'name_en': nameEn,
        'name_om': nameOm,
        'name_ti': nameTi,
        'icon_path': iconPath,
        'intention': intention,
        'color': color,
        'sort_order': sortOrder,
        'is_visible': isVisible ? 1 : 0,
        'created_at': createdAt,
      };
}

/// Many-to-many link placing a canonical tileKey inside a [CommunicationFolder].
class FolderItem {
  const FolderItem({
    required this.folderId,
    required this.tileKey,
    this.sortOrder = 0,
    required this.addedAt,
  });

  final int folderId;
  final String tileKey;
  final int sortOrder;
  final int addedAt;

  factory FolderItem.fromMap(Map<String, Object?> m) => FolderItem(
        folderId: (m['folder_id'] as num).toInt(),
        tileKey: m['tile_key'] as String,
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
        addedAt: (m['added_at'] as num?)?.toInt() ?? 0,
      );

  Map<String, Object?> toMap() => {
        'folder_id': folderId,
        'tile_key': tileKey,
        'sort_order': sortOrder,
        'added_at': addedAt,
      };
}

/// Persisted favorite tile record including optional default intention context.
class FavoriteRecord {
  const FavoriteRecord({
    required this.tileKey,
    this.sortOrder = 0,
    required this.createdAt,
    this.defaultIntention,
  });

  final String tileKey;
  final int sortOrder;
  final int createdAt;
  final String? defaultIntention;

  factory FavoriteRecord.fromMap(Map<String, Object?> m) => FavoriteRecord(
        tileKey: m['tile_key'] as String,
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
        createdAt: (m['created_at'] as num?)?.toInt() ?? 0,
        defaultIntention: m['default_intention'] as String?,
      );

  Map<String, Object?> toMap() => {
        'tile_key': tileKey,
        'sort_order': sortOrder,
        'created_at': createdAt,
        'default_intention': defaultIntention,
      };
}
