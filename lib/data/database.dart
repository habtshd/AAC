import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const _seedAsset = 'assets/seed/vocabulary.json';
const int kCurrentDatabaseVersion = 11;

/// Default category slugs mapped to each multi-category communication intention.
const Map<String, List<String>> kDefaultIntentionCategorySlugs = {
  'request': ['food', 'people', 'animals', 'objects', 'places'],
  'question': ['feelings', 'food', 'people', 'animals', 'objects', 'places'],
  'preference': ['people', 'animals', 'objects', 'places', 'feelings'],
};

/// Maps legacy v9 category slug + word_type to a default communicator_category
/// and grammar template_type when migrating pre-existing caregiver custom items.
(String category, String template) inferCommunicatorMapping(
  String? legacyCatSlug, {
  String? wordType,
}) {
  switch (legacyCatSlug) {
    case 'greetings':
      return ('responses', 'response');
    case 'feelings':
      return ('feelings', 'feeling');
    case 'food':
      return ('requests_food', 'request');
    case 'body':
      return ('requests_pain', 'pain');
    case 'people':
      return ('people', 'request');
    case 'places':
      return ('places', 'place');
    case 'actions':
      return ('actions', 'action');
    case 'objects':
    case 'animals':
      return ('things', 'request');
    case 'home':
      if (wordType == 'verb') return ('actions', 'action');
      return ('responses', 'response');
    default:
      if (wordType == 'verb' || wordType == 'action') return ('actions', 'action');
      if (wordType == 'feeling') return ('feelings', 'feeling');
      if (wordType == 'place') return ('places', 'place');
      if (wordType == 'body') return ('requests_pain', 'pain');
      if (wordType == 'greeting' || wordType == 'response' || wordType == 'core') {
        return ('responses', 'response');
      }
      return ('things', 'request');
  }
}

/// Reads SQLite header bytes 60..63 (`user_version`) and creates a pre-migration
/// backup (`<dbPath>.v<version>.bak`) before upgrading to [targetVersion].
Future<String?> backupDatabaseBeforeMigration(
  String dbPath, {
  int targetVersion = kCurrentDatabaseVersion,
}) async {
  if (kIsWeb || dbPath.isEmpty || dbPath == inMemoryDatabasePath) return null;
  final dbFile = File(dbPath);
  if (!dbFile.existsSync()) return null;
  final length = dbFile.lengthSync();
  if (length <= 0) return null;

  var userVersion = 0;
  if (length >= 100) {
    RandomAccessFile? raf;
    try {
      raf = dbFile.openSync(mode: FileMode.read);
      final header = raf.readSync(64);
      if (header.length >= 64) {
        userVersion =
            ByteData.sublistView(header, 60, 64).getUint32(0, Endian.big);
      }
    } catch (_) {
      userVersion = 0;
    } finally {
      raf?.closeSync();
    }
  }

  if (userVersion >= targetVersion) return null;

  final versionTag = userVersion > 0 ? userVersion : 9;
  final bakPath = '$dbPath.v$versionTag.bak';
  final bakFile = File(bakPath);
  if (!bakFile.existsSync()) {
    dbFile.copySync(bakPath);
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('$dbPath$suffix');
      if (sidecar.existsSync()) {
        sidecar.copySync('$bakPath$suffix');
      }
    }
  }
  return bakPath;
}

Future<Database> openAppDatabase({
  String? dbPathOverride,
  String fileName = 'aac.db',
  DatabaseFactory? factoryOverride,
  AssetBundle? bundleOverride,
}) async {
  final path = dbPathOverride ?? p.join(await getDatabasesPath(), fileName);
  await backupDatabaseBeforeMigration(
    path,
    targetVersion: kCurrentDatabaseVersion,
  );
  final factory = factoryOverride ?? databaseFactory;
  final db = await factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: kCurrentDatabaseVersion,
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
          position INTEGER NOT NULL DEFAULT 0,
          article_en TEXT NOT NULL DEFAULT '',
          article_am TEXT NOT NULL DEFAULT '',
          article_om TEXT NOT NULL DEFAULT '',
          article_ti TEXT NOT NULL DEFAULT '',
          is_plural_en INTEGER NOT NULL DEFAULT 0,
          is_plural_am INTEGER NOT NULL DEFAULT 0,
          is_plural_om INTEGER NOT NULL DEFAULT 0,
          is_plural_ti INTEGER NOT NULL DEFAULT 0,
          sentence_override_en TEXT,
          sentence_override_am TEXT,
          sentence_override_om TEXT,
          sentence_override_ti TEXT,
          audio_en TEXT,
          audio_am TEXT,
          audio_om TEXT,
          audio_ti TEXT,
          image_path TEXT,
          communicator_category TEXT,
          also_in_categories TEXT,
          template_type TEXT,
          is_hidden INTEGER NOT NULL DEFAULT 0,
          placeholder_symbol INTEGER NOT NULL DEFAULT 0,
          needs_native_review INTEGER NOT NULL DEFAULT 0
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
        await db.execute('''
        CREATE TABLE favorites(
          tile_key TEXT PRIMARY KEY,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          default_intention TEXT CHECK (default_intention IS NULL OR default_intention IN ('greeting','response','request','question','preference'))
        )''');
        await db.execute('''
        CREATE TABLE recent_tiles(
          tile_key TEXT PRIMARY KEY,
          spoken_text TEXT,
          use_count INTEGER NOT NULL DEFAULT 1,
          used_at INTEGER NOT NULL
        )''');
        await db.execute('''
        CREATE TABLE communicator_tile_prefs(
          tile_key TEXT PRIMARY KEY,
          communicator_category TEXT,
          custom_position INTEGER,
          is_hidden INTEGER NOT NULL DEFAULT 0
        )''');
        await _createV11Schema(db);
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
      if (oldVersion < 10) {
        for (final sql in [
          "ALTER TABLE items ADD COLUMN article_en TEXT NOT NULL DEFAULT ''",
          "ALTER TABLE items ADD COLUMN article_am TEXT NOT NULL DEFAULT ''",
          "ALTER TABLE items ADD COLUMN article_om TEXT NOT NULL DEFAULT ''",
          "ALTER TABLE items ADD COLUMN article_ti TEXT NOT NULL DEFAULT ''",
          'ALTER TABLE items ADD COLUMN is_plural_en INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN is_plural_am INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN is_plural_om INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN is_plural_ti INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN sentence_override_en TEXT',
          'ALTER TABLE items ADD COLUMN sentence_override_am TEXT',
          'ALTER TABLE items ADD COLUMN sentence_override_om TEXT',
          'ALTER TABLE items ADD COLUMN sentence_override_ti TEXT',
          'ALTER TABLE items ADD COLUMN audio_en TEXT',
          'ALTER TABLE items ADD COLUMN audio_am TEXT',
          'ALTER TABLE items ADD COLUMN audio_om TEXT',
          'ALTER TABLE items ADD COLUMN audio_ti TEXT',
          'ALTER TABLE items ADD COLUMN image_path TEXT',
          'ALTER TABLE items ADD COLUMN communicator_category TEXT',
          'ALTER TABLE items ADD COLUMN also_in_categories TEXT',
          'ALTER TABLE items ADD COLUMN template_type TEXT',
          'ALTER TABLE items ADD COLUMN is_hidden INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN placeholder_symbol INTEGER NOT NULL DEFAULT 0',
          'ALTER TABLE items ADD COLUMN needs_native_review INTEGER NOT NULL DEFAULT 0',
        ]) {
          try {
            await db.execute(sql);
          } catch (_) {}
        }
        await db.execute('''
          CREATE TABLE IF NOT EXISTS favorites(
            tile_key TEXT PRIMARY KEY,
            sort_order INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS recent_tiles(
            tile_key TEXT PRIMARY KEY,
            spoken_text TEXT,
            use_count INTEGER NOT NULL DEFAULT 1,
            used_at INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS communicator_tile_prefs(
            tile_key TEXT PRIMARY KEY,
            communicator_category TEXT,
            custom_position INTEGER,
            is_hidden INTEGER NOT NULL DEFAULT 0
          )''');

        // Migrate every pre-existing v9 custom caregiver item into the v10 structure.
        final langRows = await db.query(
          'settings',
          columns: ['value'],
          where: 'name = ?',
          whereArgs: ['app_language'],
        );
        final activeLang = langRows.isEmpty
            ? 'am'
            : ((langRows.first['value'] as String?) ?? 'am');

        final catRows = await db.query('categories', columns: ['id', 'slug']);
        final catSlugById = <int, String>{
          for (final r in catRows)
            r['id'] as int: (r['slug'] as String?) ?? '',
        };

        final layoutRows = await db.query('user_layouts');
        final layoutPosById = <int, int>{
          for (final r in layoutRows)
            r['tile_id'] as int: r['position'] as int,
        };

        final customRows = await db.query('items', where: 'is_custom = 1');
        for (final row in customRows) {
          final id = row['id'] as int;
          final catId = row['category_id'] as int;
          final wordType = row['word_type'] as String?;
          final legacySym = row['symbol_path'] as String?;
          final legacyAud = row['audio_path'] as String?;
          final pos = layoutPosById[id] ??
              (row['position'] as int?) ??
              (row['sort_order'] as int?) ??
              0;

          final (inferredCat, inferredTpl) = inferCommunicatorMapping(
            catSlugById[catId],
            wordType: wordType,
          );

          final existingCommCat = row['communicator_category'] as String?;
          final existingTpl = row['template_type'] as String?;
          final existingImg = row['image_path'] as String?;
          final existingAudAm = row['audio_am'] as String?;
          final updates = <String, Object?>{
            'communicator_category':
                (existingCommCat != null && existingCommCat.isNotEmpty)
                    ? existingCommCat
                    : inferredCat,
            'template_type': (existingTpl != null && existingTpl.isNotEmpty)
                ? existingTpl
                : inferredTpl,
            'image_path':
                (existingImg != null && existingImg.isNotEmpty)
                    ? existingImg
                    : legacySym,
            'position': pos,
            'is_hidden': 0,
          };

          if (legacyAud != null && legacyAud.trim().isNotEmpty) {
            if (existingAudAm == null || existingAudAm.isEmpty) {
              updates['audio_am'] = legacyAud;
            }
            if (activeLang == 'en' ||
                activeLang == 'om' ||
                activeLang == 'ti') {
              final col = 'audio_$activeLang';
              final existingLangAud = row[col] as String?;
              if (existingLangAud == null || existingLangAud.isEmpty) {
                updates[col] = legacyAud;
              }
            }
          }

          await db.update(
            'items',
            updates,
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
      if (oldVersion < 11) {
        await _createV11Schema(db);
        try {
          await db.execute(
            "ALTER TABLE favorites ADD COLUMN default_intention TEXT CHECK (default_intention IS NULL OR default_intention IN ('greeting','response','request','question','preference'))",
          );
        } catch (_) {}
        await _ensureV11Mappings(db);
      }
      },
    ),
  );
  await _seedIfNeeded(db, bundle: bundleOverride);
  await _ensureV11Mappings(db);
  return db;
}

Future<void> _createV11Schema(Database db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS intention_categories(
      intention TEXT NOT NULL CHECK (intention IN ('greeting','response','request','question','preference')),
      category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_visible INTEGER NOT NULL DEFAULT 1,
      PRIMARY KEY (intention, category_id)
    )''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_intention_categories_order ON intention_categories(intention, is_visible, sort_order)',
  );
  await db.execute('''
    CREATE TABLE IF NOT EXISTS item_categories(
      tile_key TEXT NOT NULL,
      category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
      sort_order INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (tile_key, category_id)
    )''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_item_categories_cat ON item_categories(category_id, sort_order)',
  );
  await db.execute('''
    CREATE TABLE IF NOT EXISTS item_context_expressions(
      tile_key TEXT NOT NULL,
      intention TEXT NOT NULL CHECK (intention IN ('greeting','response','request','question','preference')),
      text_am TEXT,
      text_en TEXT,
      text_om TEXT,
      text_ti TEXT,
      audio_am TEXT,
      audio_en TEXT,
      audio_om TEXT,
      audio_ti TEXT,
      is_custom_override INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (tile_key, intention)
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS folders(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name_am TEXT NOT NULL,
      name_en TEXT,
      name_om TEXT,
      name_ti TEXT,
      icon_path TEXT,
      color INTEGER NOT NULL DEFAULT 4282735204,
      intention TEXT CHECK (intention IS NULL OR intention IN ('greeting','response','request','question','preference')),
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_visible INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS folder_items(
      folder_id INTEGER NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
      tile_key TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      added_at INTEGER NOT NULL,
      PRIMARY KEY (folder_id, tile_key)
    )''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_folder_items_folder ON folder_items(folder_id, sort_order)',
  );
}

Future<void> _ensureV11Mappings(Database db) async {
  final catRows = await db.query('categories', columns: ['id', 'slug']);
  if (catRows.isEmpty) return;
  final catIdBySlug = <String, int>{
    for (final r in catRows)
      if (r['slug'] != null) (r['slug'] as String): r['id'] as int,
  };

  for (final entry in kDefaultIntentionCategorySlugs.entries) {
    final intention = entry.key;
    final slugs = entry.value;
    for (int i = 0; i < slugs.length; i++) {
      final catId = catIdBySlug[slugs[i]];
      if (catId == null) continue;
      await db.rawInsert('''
        INSERT OR IGNORE INTO intention_categories(intention, category_id, sort_order, is_visible)
        VALUES (?, ?, ?, 1)
      ''', [intention, catId, i]);
    }
  }

  final itemRows = await db.query(
    'items',
    columns: [
      'id',
      'slug',
      'category_id',
      'communicator_category',
      'is_custom',
      'sort_order',
      'also_in_categories',
    ],
  );
  final bodyCatId = catIdBySlug['body'];
  final feelingsCatId = catIdBySlug['feelings'];
  for (final row in itemRows) {
    final id = row['id'] as int;
    final isCustom = (row['is_custom'] as int?) == 1;
    final slug = (row['slug'] as String?)?.trim();
    final tileKey =
        isCustom ? 'custom:$id' : ((slug != null && slug.isNotEmpty) ? slug : 'seed:$id');
    final rawCatId = row['category_id'] as int;
    final commCat = (row['communicator_category'] as String?)?.trim();
    final catId = (!isCustom &&
            rawCatId == feelingsCatId &&
            commCat == 'requests_pain' &&
            bodyCatId != null)
        ? bodyCatId
        : rawCatId;
    final sortOrder = (row['sort_order'] as int?) ?? 0;

    await db.rawInsert('''
      INSERT OR IGNORE INTO item_categories(tile_key, category_id, sort_order)
      VALUES (?, ?, ?)
    ''', [tileKey, catId, sortOrder]);

    final rawAlso = row['also_in_categories'] as String?;
    if (rawAlso != null && rawAlso.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAlso) as List;
        for (final entry in decoded) {
          final entrySlug = entry.toString();
          final alsoCatId = catIdBySlug[entrySlug] ??
              (entrySlug == 'requests_pain' ? bodyCatId : null);
          if (alsoCatId != null) {
            await db.rawInsert('''
              INSERT OR IGNORE INTO item_categories(tile_key, category_id, sort_order)
              VALUES (?, ?, ?)
            ''', [tileKey, alsoCatId, sortOrder]);
          }
        }
      } catch (_) {}
    }
  }
}

Future<void> _seedIfNeeded(Database db, {AssetBundle? bundle}) async {
  final source = bundle ?? rootBundle;
  final data = jsonDecode(await source.loadString(_seedAsset, cache: false))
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

        final ov = item['sentence_override'] as Map<String, dynamic>?;
        final symPath = (item['symbol'] as String?) ?? 'symbols/$rawSlug.png';
        final audPath = (item['audio'] as String?) ?? 'audio/am/$rawSlug.mp3';
        final alsoIn = item['also_in_categories'] as List<dynamic>?;

        final itemValues = {
          'slug': slug,
          'category_id': catId,
          'subcategory_id': subcatId,
          'label_am': item['am'],
          'label_en': item['en'],
          'label_om': item['om'],
          'label_ti': item['ti'],
          'symbol_path': symPath,
          'audio_path': audPath,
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
          'article_en': (item['article'] as String?) ?? '',
          'article_am': (item['article_am'] as String?) ?? '',
          'article_om': (item['article_om'] as String?) ?? '',
          'article_ti': (item['article_ti'] as String?) ?? '',
          'is_plural_en': (item['is_plural'] == true) ? 1 : 0,
          'is_plural_am': (item['is_plural_am'] == true) ? 1 : 0,
          'is_plural_om': (item['is_plural_om'] == true) ? 1 : 0,
          'is_plural_ti': (item['is_plural_ti'] == true) ? 1 : 0,
          'sentence_override_en': ov?['en'],
          'sentence_override_am': ov?['am'],
          'sentence_override_om': ov?['om'],
          'sentence_override_ti': ov?['ti'],
          'audio_en': 'audio/en/$rawSlug.mp3',
          'audio_am': audPath,
          'audio_om': 'audio/om/$rawSlug.mp3',
          'audio_ti': 'audio/ti/$rawSlug.mp3',
          'image_path': symPath,
          'communicator_category': item['communicator_category'],
          'also_in_categories': alsoIn != null ? jsonEncode(alsoIn) : null,
          'template_type': item['template_type'],
          'is_hidden': 0,
          'placeholder_symbol': (item['placeholder_symbol'] == true) ? 1 : 0,
          'needs_native_review': (ov?['needs_native_review'] == true) ? 1 : 0,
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
