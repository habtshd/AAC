class Category {
  const Category({
    required this.id,
    required this.slug,
    required this.nameAm,
    required this.nameEn,
    required this.color,
    required this.sortOrder,
  });

  final int id;
  final String slug;
  final String nameAm;
  final String nameEn;
  final int color;
  final int sortOrder;

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int,
        slug: m['slug'] as String,
        nameAm: m['name_am'] as String,
        nameEn: m['name_en'] as String,
        color: m['color'] as int,
        sortOrder: m['sort_order'] as int,
      );
}

class Item {
  const Item({
    required this.id,
    required this.categoryId,
    required this.labelAm,
    this.labelEn,
    this.symbolPath,
    this.audioPath,
    this.isCustom = false,
  });

  final int id;
  final int categoryId;
  final String labelAm;
  final String? labelEn;

  /// Relative to assets/ (seeded items) or an absolute file path (custom items).
  final String? symbolPath;
  final String? audioPath;
  final bool isCustom;

  factory Item.fromMap(Map<String, Object?> m) => Item(
        id: m['id'] as int,
        categoryId: m['category_id'] as int,
        labelAm: m['label_am'] as String,
        labelEn: m['label_en'] as String?,
        symbolPath: m['symbol_path'] as String?,
        audioPath: m['audio_path'] as String?,
        isCustom: (m['is_custom'] as int) == 1,
      );
}

class AppSettings {
  const AppSettings({
    this.gridColumns = 3,
    this.touchDelayMs = 0,
    this.clipGapMs = 80,
    this.highContrast = false,
    this.textSize = 0,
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

  AppSettings copyWith({
    int? gridColumns,
    int? touchDelayMs,
    int? clipGapMs,
    bool? highContrast,
    int? textSize,
  }) =>
      AppSettings(
        gridColumns: gridColumns ?? this.gridColumns,
        touchDelayMs: touchDelayMs ?? this.touchDelayMs,
        clipGapMs: clipGapMs ?? this.clipGapMs,
        highContrast: highContrast ?? this.highContrast,
        textSize: textSize ?? this.textSize,
      );
}
