import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

abstract class Repository {
  factory Repository(Database db) = SqliteRepository;

  Future<List<Category>> categories();
  Future<List<Item>> items(int categoryId);
  Future<Item?> getItem(int id);
  Future<List<Item>> allItems();
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  });
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]);
  Future<void> deleteCustomItem(int id);
  Future<AppSettings> loadSettings();
  Future<void> saveSetting(String name, String value);
  Future<String?> getSetting(String name);
}

class SqliteRepository implements Repository {
  SqliteRepository(this._db);

  final Database _db;

  @override
  Future<List<Category>> categories() async {
    final rows = await _db.query('categories', orderBy: 'sort_order');
    return rows.map(Category.fromMap).toList();
  }

  @override
  Future<List<Item>> items(int categoryId) async {
    final rows = await _db.query(
      'items',
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: 'sort_order, id',
    );
    return rows.map(Item.fromMap).toList();
  }

  @override
  Future<Item?> getItem(int id) async {
    final rows = await _db.query('items', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Item.fromMap(rows.first);
  }

  @override
  Future<List<Item>> allItems() async {
    final rows =
        await _db.query('items', orderBy: 'category_id, sort_order, id');
    return rows.map(Item.fromMap).toList();
  }

  @override
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  }) async {
    final res = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM items WHERE category_id = ?',
      [categoryId],
    );
    return _db.insert('items', {
      'category_id': categoryId,
      'label_am': labelAm,
      'label_en': labelEn,
      'symbol_path': symbolPath,
      'audio_path': audioPath,
      'is_custom': 1,
      'sort_order': res.first['n'] as int,
    });
  }

  @override
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]) async {
    await _db.update(
      'items',
      {
        'label_am': labelAm,
        'label_en': labelEn,
        'symbol_path': symbolPath,
        'audio_path': audioPath,
      },
      where: 'id = ? AND is_custom = 1',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteCustomItem(int id) =>
      _db.delete('items', where: 'id = ? AND is_custom = 1', whereArgs: [id]);

  @override
  Future<AppSettings> loadSettings() async {
    final rows = await _db.query('settings');
    final m = {for (final r in rows) r['name'] as String: r['value'] as String};
    return AppSettings(
      gridColumns: int.tryParse(m['grid_columns'] ?? '') ?? 3,
      touchDelayMs: int.tryParse(m['touch_delay_ms'] ?? '') ?? 0,
      clipGapMs: int.tryParse(m['clip_gap_ms'] ?? '') ?? 80,
      highContrast: (m['high_contrast'] ?? 'false') == 'true',
      textSize: int.tryParse(m['text_size'] ?? '') ?? 0,
    );
  }

  @override
  Future<void> saveSetting(String name, String value) => _db.insert(
        'settings',
        {'name': name, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<String?> getSetting(String name) async {
    final rows =
        await _db.query('settings', where: 'name = ?', whereArgs: [name]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }
}

/// Fallback offline repository when running on desktop environments where sqflite is unavailable.
class InMemoryRepository implements Repository {
  InMemoryRepository(this._categories, this._items);

  final List<Category> _categories;
  final List<Item> _items;
  final Map<String, String> _settings = {};

  static Future<InMemoryRepository> loadFromSeed() async {
    final str = await rootBundle.loadString('assets/seed/vocabulary.json');
    final data = jsonDecode(str) as Map<String, dynamic>;
    final categories = <Category>[];
    final items = <Item>[];

    var catId = 1;
    var itemId = 1;
    for (final c in data['categories'] as List) {
      final cat = c as Map<String, dynamic>;
      final slug = cat['slug'] as String;
      final currentCatId = catId++;
      categories.add(Category(
        id: currentCatId,
        slug: slug,
        nameAm: cat['name_am'] as String,
        nameEn: cat['name_en'] as String,
        color: int.parse((cat['color'] as String).replaceFirst('#', ''),
                radix: 16) |
            0xFF000000,
        sortOrder: categories.length,
      ));

      for (final i in cat['items'] as List) {
        final item = i as Map<String, dynamic>;
        final itemSlug = '$slug.${item['slug']}';
        items.add(Item(
          id: itemId++,
          categoryId: currentCatId,
          labelAm: item['am'] as String,
          labelEn: item['en'] as String?,
          symbolPath: item['symbol'] as String? ?? 'symbols/$itemSlug.png',
          audioPath: item['audio'] as String? ?? 'audio/am/$itemSlug.mp3',
          isCustom: false,
        ));
      }
    }
    return InMemoryRepository(categories, items);
  }

  @override
  Future<List<Category>> categories() async => List.unmodifiable(_categories);

  @override
  Future<List<Item>> items(int categoryId) async =>
      _items.where((it) => it.categoryId == categoryId).toList();

  @override
  Future<Item?> getItem(int id) async {
    for (final it in _items) {
      if (it.id == id) return it;
    }
    return null;
  }

  @override
  Future<List<Item>> allItems() async => List.unmodifiable(_items);

  @override
  Future<int> addCustomItem({
    required int categoryId,
    required String labelAm,
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  }) async {
    final id = _items.length + 1;
    _items.add(Item(
      id: id,
      categoryId: categoryId,
      labelAm: labelAm,
      labelEn: labelEn,
      symbolPath: symbolPath,
      audioPath: audioPath,
      isCustom: true,
    ));
    return id;
  }

  @override
  Future<void> updateCustomItem(
    int id,
    String labelAm, [
    String? labelEn,
    String? symbolPath,
    String? audioPath,
  ]) async {
    final index = _items.indexWhere((it) => it.id == id && it.isCustom);
    if (index != -1) {
      final old = _items[index];
      _items[index] = Item(
        id: old.id,
        categoryId: old.categoryId,
        labelAm: labelAm,
        labelEn: labelEn,
        symbolPath: symbolPath,
        audioPath: audioPath,
        isCustom: true,
      );
    }
  }

  @override
  Future<void> deleteCustomItem(int id) async {
    _items.removeWhere((it) => it.id == id && it.isCustom);
  }

  @override
  Future<AppSettings> loadSettings() async {
    return AppSettings(
      gridColumns: int.tryParse(_settings['grid_columns'] ?? '') ?? 3,
      touchDelayMs: int.tryParse(_settings['touch_delay_ms'] ?? '') ?? 0,
      clipGapMs: int.tryParse(_settings['clip_gap_ms'] ?? '') ?? 80,
      highContrast: (_settings['high_contrast'] ?? 'false') == 'true',
      textSize: int.tryParse(_settings['text_size'] ?? '') ?? 0,
    );
  }

  @override
  Future<void> saveSetting(String name, String value) async {
    _settings[name] = value;
  }

  @override
  Future<String?> getSetting(String name) async => _settings[name];
}
