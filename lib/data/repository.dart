import 'package:sqflite/sqflite.dart';

import 'models.dart';

class Repository {
  Repository(this._db);

  final Database _db;

  Future<List<Category>> categories() async {
    final rows = await _db.query('categories', orderBy: 'sort_order');
    return rows.map(Category.fromMap).toList();
  }

  Future<List<Item>> items(int categoryId) async {
    final rows = await _db.query(
      'items',
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: 'sort_order, id',
    );
    return rows.map(Item.fromMap).toList();
  }

  Future<Item?> getItem(int id) async {
    final rows = await _db.query('items', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Item.fromMap(rows.first);
  }

  Future<List<Item>> allItems() async {
    final rows =
        await _db.query('items', orderBy: 'category_id, sort_order, id');
    return rows.map(Item.fromMap).toList();
  }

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

  Future<void> deleteCustomItem(int id) =>
      _db.delete('items', where: 'id = ? AND is_custom = 1', whereArgs: [id]);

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

  Future<void> saveSetting(String name, String value) => _db.insert(
        'settings',
        {'name': name, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<String?> getSetting(String name) async {
    final rows =
        await _db.query('settings', where: 'name = ?', whereArgs: [name]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }
}
