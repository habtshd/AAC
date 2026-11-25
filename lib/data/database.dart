import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const _seedAsset = 'assets/seed/vocabulary.json';

Future<Database> openAppDatabase() async {
  final path = p.join(await getDatabasesPath(), 'aac.db');
  final db = await openDatabase(
    path,
    version: 9,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE categories(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          slug TEXT UNIQUE,
          name_am TEXT NOT NULL,
          name_en TEXT NOT NULL,
          name_om TEXT,
          name_ti TEXT,
          color INTEGER NOT NULL,
          icon TEXT,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      await db.execute('''
        CREATE TABLE subcategories(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          slug TEXT NOT NULL,
          name_am TEXT NOT NULL,
          name_en TEXT,
          name_om TEXT,
          name_ti TEXT,
          icon TEXT,
          sort_order INTEGER NOT NULL DEFAULT 0
        )''');
      await db.execute('''
        CREATE TABLE items(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          slug TEXT UNIQUE,
          category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
          subcategory_id INTEGER REFERENCES subcategories(id) ON DELETE SET NULL,
          label_am TEXT NOT NULL,
          label_en TEXT,
          label_om TEXT,
          label_ti TEXT,
          symbol_path TEXT,
          audio_path TEXT,
          tts_text TEXT,
          word_type TEXT,
          grammar_role TEXT,
          person_gender TEXT,
          semantic_tags TEXT,
          accepts_tags TEXT,
          has_related INTEGER NOT NULL DEFAULT 0,
          related_json TEXT,
          is_custom INTEGER NOT NULL DEFAULT 0,
          is_quick_access INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0,
          position INTEGER NOT NULL DEFAULT 0
        )''');
      await db.execute(
          'CREATE INDEX idx_items_category ON items(category_id, sort_order)');
      await db.execute('''
        CREATE TABLE user_layouts(
          tile_id INTEGER PRIMARY KEY,
          position INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE saved_sentences(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tile_ids TEXT NOT NULL,
          sentence_text TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE settings(
          name TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE word_transitions(
          prev2 TEXT NOT NULL,
          prev1 TEXT NOT NULL,
          next_label TEXT NOT NULL,
          count INTEGER NOT NULL DEFAULT 1,
          PRIMARY KEY (prev2, prev1, next_label)
        )''');
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS subcategories(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
            slug TEXT NOT NULL,
            name_am TEXT NOT NULL,
            name_en TEXT,
            icon TEXT,
            sort_order INTEGER NOT NULL DEFAULT 0
          )''');
        try {
          await db.execute(
              'ALTER TABLE items ADD COLUMN subcategory_id INTEGER REFERENCES subcategories(id) ON DELETE SET NULL');
        } catch (_) {}
        try {
          await db.execute(
              'ALTER TABLE items ADD COLUMN has_related INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
        try {
          await db.execute(
              'ALTER TABLE items ADD COLUMN is_quick_access INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
      }
      if (oldVersion < 3) {
        try {
          await db.execute('ALTER TABLE categories ADD COLUMN icon TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE items ADD COLUMN tts_text TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE items ADD COLUMN word_type TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE items ADD COLUMN related_json TEXT');
        } catch (_) {}
        try {
          await db.execute(
              'ALTER TABLE items ADD COLUMN position INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
        await db.execute('''
          CREATE TABLE IF NOT EXISTS user_layouts(
            tile_id INTEGER PRIMARY KEY,
            position INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS saved_sentences(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tile_ids TEXT NOT NULL,
            sentence_text TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )''');
      }
      if (oldVersion < 4) {
        // Version 4: new categories (places, actions, body, animals) added via seed bump
        // No schema changes needed — seed_version check in _seedIfNeeded handles data
      }
      if (oldVersion < 5) {
        // Version 5: expanded categories with items < 10 (places, actions, body, animals to 16 items each)
        // No schema changes needed — seed_version check in _seedIfNeeded handles data
      }
      if (oldVersion < 6) {
        // Version 6: expanded all 10 categories with 11+ new items each (316 items total)
        // No schema changes needed — seed_version check in _seedIfNeeded handles data
      }
      if (oldVersion < 7) {
        // Version 7: updated audio paths to use bare slug (audio/am/$rawSlug.mp3)
        // seed_version check in _seedIfNeeded handles data
      }
      if (oldVersion < 8) {
        for (final col in [
          'grammar_role TEXT',
          'person_gender TEXT',
          'semantic_tags TEXT',
          'accepts_tags TEXT',
        ]) {
          try {
            await db.execute('ALTER TABLE items ADD COLUMN $col');
          } catch (_) {}
        }
        await db.execute('''
          CREATE TABLE IF NOT EXISTS word_transitions(
            prev2 TEXT NOT NULL,
            prev1 TEXT NOT NULL,
            next_label TEXT NOT NULL,
            count INTEGER NOT NULL DEFAULT 1,
            PRIMARY KEY (prev2, prev1, next_label)
          )''');
      }
      if (oldVersion < 9) {
        for (final sql in [
          'ALTER TABLE categories ADD COLUMN name_om TEXT',
          'ALTER TABLE categories ADD COLUMN name_ti TEXT',
          'ALTER TABLE subcategories ADD COLUMN name_om TEXT',
          'ALTER TABLE subcategories ADD COLUMN name_ti TEXT',
          'ALTER TABLE items ADD COLUMN label_om TEXT',
          'ALTER TABLE items ADD COLUMN label_ti TEXT',
        ]) {
          try {
            await db.execute(sql);
          } catch (_) {}
        }
      }
    },
  );
  await _seedIfNeeded(db);
  return db;
}

Future<void> _seedIfNeeded(Database db) async {
  final data = jsonDecode(await rootBundle.loadString(_seedAsset, cache: false))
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

      final catValues = {
        'slug': catSlug,
        'name_am': cat['name_am'],
        'name_en': cat['name_en'] ?? '',
        'name_om': cat['name_om'],
        'name_ti': cat['name_ti'],
        'color': _parseColor(cat['color'] as String),
        'icon': cat['icon'],
        'sort_order': catOrder++,
      };

      final existingCat = await txn.query(
        'categories',
        columns: ['id'],
        where: 'slug = ?',
        whereArgs: [catSlug],
      );
      final int catId;
      if (existingCat.isNotEmpty) {
        catId = existingCat.first['id'] as int;
        await txn.update(
          'categories',
          catValues,
          where: 'id = ?',
          whereArgs: [catId],
        );
      } else {
        catId = await txn.insert('categories', catValues);
      }

      final subcatMap = <String, int>{};
      final activeSubSlugs = <String>[];
      if (cat['subcategories'] != null) {
        var subOrder = 0;
        for (final sub in cat['subcategories'] as List) {
          final subMap = sub as Map<String, dynamic>;
          final subSlug = subMap['slug'] as String;
          activeSubSlugs.add(subSlug);
          final subValues = {
            'category_id': catId,
            'slug': subSlug,
            'name_am': subMap['name_am'],
            'name_en': subMap['name_en'],
            'name_om': subMap['name_om'],
            'name_ti': subMap['name_ti'],
            'icon': subMap['icon'],
            'sort_order': subOrder++,
          };
          final existingSub = await txn.query(
            'subcategories',
            columns: ['id'],
            where: 'category_id = ? AND slug = ?',
            whereArgs: [catId, subSlug],
          );
          if (existingSub.isNotEmpty) {
            final subId = existingSub.first['id'] as int;
            await txn.update(
              'subcategories',
              subValues,
              where: 'id = ?',
              whereArgs: [subId],
            );
            subcatMap[subSlug] = subId;
          } else {
            final subId = await txn.insert('subcategories', subValues);
            subcatMap[subSlug] = subId;
          }
        }
      }
      if (activeSubSlugs.isNotEmpty) {
        final subPlaceholders = List.filled(activeSubSlugs.length, '?').join(',');
        await txn.delete(
          'subcategories',
          where: 'category_id = ? AND slug NOT IN ($subPlaceholders)',
          whereArgs: [catId, ...activeSubSlugs],
        );
      } else {
        await txn.delete(
          'subcategories',
          where: 'category_id = ?',
          whereArgs: [catId],
        );
      }

      var itemOrder = 0;
      final activeSlugs = <String>[];
      for (final i in cat['items'] as List) {
        final item = i as Map<String, dynamic>;
        final rawSlug = item['slug'] as String;
        final slug = '$catSlug.$rawSlug';
        activeSlugs.add(slug);
        final subSlug = item['subcategory'] as String?;
        final subcatId = subSlug != null ? subcatMap[subSlug] : null;

        final itemValues = {
          'slug': slug,
          'category_id': catId,
          'subcategory_id': subcatId,
          'label_am': item['am'],
          'label_en': item['en'],
          'label_om': item['om'],
          'label_ti': item['ti'],
          'symbol_path': item['symbol'] ?? 'symbols/$rawSlug.png',
          'audio_path': item['audio'] ?? 'audio/am/$rawSlug.mp3',
          'tts_text': item['tts_text'] ?? item['am'],
          'word_type': item['word_type'],
          'grammar_role': item['grammar_role'],
          'person_gender': item['person_gender'],
          'semantic_tags': item['semantic_tags'] != null
              ? jsonEncode(item['semantic_tags'])
              : null,
          'accepts_tags': item['accepts_tags'] != null
              ? jsonEncode(item['accepts_tags'])
              : null,
          'is_custom': 0,
          'has_related': (item['has_related'] == true) ? 1 : 0,
          'related_json': item['related'] != null ? jsonEncode(item['related']) : null,
          'is_quick_access': (item['quick_access'] == true) ? 1 : 0,
          'sort_order': itemOrder,
          'position': itemOrder,
        };

        final existingItem = await txn.query(
          'items',
          columns: ['id'],
          where: 'slug = ?',
          whereArgs: [slug],
        );
        if (existingItem.isNotEmpty) {
          await txn.update(
            'items',
            itemValues,
            where: 'id = ?',
            whereArgs: [existingItem.first['id']],
          );
        } else {
          await txn.insert('items', itemValues);
        }
        itemOrder++;
      }

      if (activeSlugs.isNotEmpty) {
        final placeholders = List.filled(activeSlugs.length, '?').join(',');
        await txn.delete(
          'items',
          where: 'category_id = ? AND is_custom = 0 AND slug NOT IN ($placeholders)',
          whereArgs: [catId, ...activeSlugs],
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
