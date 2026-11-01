import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const _seedAsset = 'assets/seed/vocabulary.json';

Future<Database> openAppDatabase() async {
  final path = p.join(await getDatabasesPath(), 'aac.db');
  final db = await openDatabase(
    path,
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE categories(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          slug TEXT UNIQUE,
          name_am TEXT NOT NULL,
          name_en TEXT NOT NULL,
          color INTEGER NOT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      await db.execute('''
        CREATE TABLE items(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          slug TEXT UNIQUE,
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          label_am TEXT NOT NULL,
          label_en TEXT,
          symbol_path TEXT,
          audio_path TEXT,
          is_custom INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      await db.execute(
          'CREATE INDEX idx_items_category ON items(category_id, sort_order)');
      await db.execute('''
        CREATE TABLE settings(
          name TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
    },
  );
  await _seedIfNeeded(db);
  return db;
}

/// Loads assets/seed/vocabulary.json into SQLite when its version is newer
/// than the stored one. Inserts use ConflictAlgorithm.ignore, so re-seeding
/// adds new built-in items without overwriting caregiver edits or custom items.
Future<void> _seedIfNeeded(Database db) async {
  final data = jsonDecode(await rootBundle.loadString(_seedAsset))
      as Map<String, dynamic>;
  final version = data['version'] as int;

  final stored = await db
      .query('settings', where: 'name = ?', whereArgs: ['seed_version']);
  final current =
      stored.isEmpty ? 0 : int.parse(stored.first['value'] as String);
  if (current >= version) return;

  await db.transaction((txn) async {
    var catOrder = 0;
    for (final c in data['categories'] as List) {
      final cat = c as Map<String, dynamic>;
      final catSlug = cat['slug'] as String;

      await txn.insert(
        'categories',
        {
          'slug': catSlug,
          'name_am': cat['name_am'],
          'name_en': cat['name_en'],
          'color': _parseColor(cat['color'] as String),
          'sort_order': catOrder++,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final idRows = await txn.query('categories',
          columns: ['id'], where: 'slug = ?', whereArgs: [catSlug]);
      final catId = idRows.first['id'] as int;

      var itemOrder = 0;
      for (final i in cat['items'] as List) {
        final item = i as Map<String, dynamic>;
        final slug = '$catSlug.${item['slug']}';
        await txn.insert(
          'items',
          {
            'slug': slug,
            'category_id': catId,
            'label_am': item['am'],
            'label_en': item['en'],
            'symbol_path': item['symbol'] ?? 'symbols/$slug.png',
            'audio_path': item['audio'] ?? 'audio/am/$slug.mp3',
            'is_custom': 0,
            'sort_order': itemOrder++,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
    await txn.insert(
      'settings',
      {'name': 'seed_version', 'value': '$version'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  });
}

int _parseColor(String hex) =>
    int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000;
