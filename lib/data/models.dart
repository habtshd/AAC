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

  String? get image => symbolPath;
  String? get audioFile => audioPath;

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
    return labelAm;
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

  factory Item.fromMap(Map<String, Object?> m) => Item(
        id: m['id'] as int,
        categoryId: m['category_id'] as int,
        subcategoryId: m['subcategory_id'] as int?,
        slug: m['slug'] as String?,
        labelAm: m['label_am'] as String,
        labelEn: m['label_en'] as String?,
        labelOm: m['label_om'] as String?,
        labelTi: m['label_ti'] as String?,
        symbolPath: (m['symbol_path'] ?? m['image']) as String?,
        audioPath: (m['audio_path'] ?? m['audio_file']) as String?,
        ttsText: m['tts_text'] as String?,
        wordType: m['word_type'] as String?,
        grammarRole: m['grammar_role'] as String?,
        personGender: m['person_gender'] as String?,
        semanticTags: _decodeStringList(m['semantic_tags']),
        acceptsTags: _decodeStringList(m['accepts_tags']),
        hasRelated: (m['has_related'] as int?) == 1,
        relatedJson: m['related_json'] as String?,
        position: (m['position'] as int?) ?? ((m['sort_order'] as int?) ?? 0),
        isCustom: (m['is_custom'] as int?) == 1,
        isQuickAccess: (m['is_quick_access'] as int?) == 1,
      );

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
      );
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
      );
}
