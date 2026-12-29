import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ethiopian_aac/data/database.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Minimal real-SQLite3 bridge using Python stdlib `sqlite3` so Flutter VM tests
/// exercise actual SQLite DDL, PRAGMA user_version, header backups, and v9->v10 migrations.
class _PythonSqliteClient {
  _PythonSqliteClient._(this._proc, this._lines);

  final Process _proc;
  final StreamIterator<String> _lines;
  Future<void> _chain = Future.value();

  static const String _script = r'''
import json, sqlite3, sys

conns = {}
next_id = 1

def send(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    req = json.loads(line)
    op = req.get("op")
    try:
        if op == "open":
            cid = next_id
            next_id += 1
            conn = sqlite3.connect(req["path"], isolation_level=None)
            conn.row_factory = sqlite3.Row
            conns[cid] = conn
            send({"ok": True, "cid": cid})
        elif op == "close":
            cid = req["cid"]
            conn = conns.pop(cid, None)
            if conn is not None:
                conn.close()
            send({"ok": True})
        elif op == "exec":
            conn = conns[req["cid"]]
            cur = conn.cursor()
            cur.execute(req["sql"], req.get("args", []))
            send({
                "ok": True,
                "lastRowId": cur.lastrowid,
                "rowcount": cur.rowcount,
                "rows": [dict(r) for r in cur.fetchall()] if cur.description else [],
            })
        else:
            send({"ok": False, "error": f"unknown op {op}"})
    except Exception as e:
        send({"ok": False, "error": str(e)})
''';

  static Future<_PythonSqliteClient> start() async {
    final proc = await Process.start('python', ['-u', '-c', _script]);
    final lines = StreamIterator(
      proc.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    return _PythonSqliteClient._(proc, lines);
  }

  Future<Map<String, dynamic>> call(Map<String, dynamic> req) {
    final next = _chain.then((_) async {
      _proc.stdin.writeln(jsonEncode(req));
      await _proc.stdin.flush();
      if (!await _lines.moveNext()) {
        throw StateError('Python sqlite3 worker terminated unexpectedly');
      }
      final resp = jsonDecode(_lines.current) as Map<String, dynamic>;
      if (resp['ok'] != true) {
        throw StateError('SQLite error: ${resp['error']} | req=$req');
      }
      return resp;
    });
    _chain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> shutdown() async {
    _proc.kill();
    await _proc.exitCode;
  }
}

class _PyExecutor {
  _PyExecutor(this.client, this.cid);

  final _PythonSqliteClient client;
  final int cid;

  Future<void> executeSql(String sql, [List<Object?>? args]) async {
    await client.call({'op': 'exec', 'cid': cid, 'sql': sql, 'args': args ?? []});
  }

  Future<List<Map<String, Object?>>> rawQuerySql(
    String sql, [
    List<Object?>? args,
  ]) async {
    final res = await client.call(
      {'op': 'exec', 'cid': cid, 'sql': sql, 'args': args ?? []},
    );
    final rows = res['rows'] as List<dynamic>;
    return rows.map((e) => Map<String, Object?>.from(e as Map)).toList();
  }

  Future<int> rawInsertSql(String sql, [List<Object?>? args]) async {
    final res = await client.call(
      {'op': 'exec', 'cid': cid, 'sql': sql, 'args': args ?? []},
    );
    return (res['lastRowId'] as num?)?.toInt() ?? 0;
  }

  Future<int> rawUpdateSql(String sql, [List<Object?>? args]) async {
    final res = await client.call(
      {'op': 'exec', 'cid': cid, 'sql': sql, 'args': args ?? []},
    );
    return (res['rowcount'] as num?)?.toInt() ?? 0;
  }

  Future<int> insertMap(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final conflictClause = switch (conflictAlgorithm) {
      ConflictAlgorithm.replace => 'OR REPLACE ',
      ConflictAlgorithm.ignore => 'OR IGNORE ',
      _ => '',
    };
    final keys = values.keys.toList();
    final cols = keys.join(', ');
    final placeholders = List.filled(keys.length, '?').join(', ');
    final sql = 'INSERT ${conflictClause}INTO $table ($cols) VALUES ($placeholders)';
    return rawInsertSql(sql, [for (final k in keys) values[k]]);
  }

  Future<List<Map<String, Object?>>> queryMap(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    final buf = StringBuffer('SELECT ');
    if (distinct == true) buf.write('DISTINCT ');
    buf.write(columns == null || columns.isEmpty ? '*' : columns.join(', '));
    buf.write(' FROM $table');
    if (where != null && where.isNotEmpty) buf.write(' WHERE $where');
    if (groupBy != null && groupBy.isNotEmpty) buf.write(' GROUP BY $groupBy');
    if (having != null && having.isNotEmpty) buf.write(' HAVING $having');
    if (orderBy != null && orderBy.isNotEmpty) buf.write(' ORDER BY $orderBy');
    if (limit != null) buf.write(' LIMIT $limit');
    if (offset != null) buf.write(' OFFSET $offset');
    return rawQuerySql(buf.toString(), whereArgs);
  }

  Future<int> updateMap(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
  }) {
    final keys = values.keys.toList();
    final setSql = keys.map((k) => '$k = ?').join(', ');
    final sql = where != null && where.isNotEmpty
        ? 'UPDATE $table SET $setSql WHERE $where'
        : 'UPDATE $table SET $setSql';
    return rawUpdateSql(
      sql,
      [for (final k in keys) values[k], ...?whereArgs],
    );
  }

  Future<int> deleteMap(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) {
    final sql = where != null && where.isNotEmpty
        ? 'DELETE FROM $table WHERE $where'
        : 'DELETE FROM $table';
    return rawUpdateSql(sql, whereArgs);
  }
}

class _PyTransaction extends Fake implements Transaction {
  _PyTransaction(this._exec);

  final _PyExecutor _exec;

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _exec.executeSql(sql, arguments);

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) =>
      _exec.rawQuerySql(sql, arguments);

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) =>
      _exec.rawInsertSql(sql, arguments);

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) =>
      _exec.rawUpdateSql(sql, arguments);

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) =>
      _exec.rawUpdateSql(sql, arguments);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _exec.insertMap(table, values, conflictAlgorithm: conflictAlgorithm);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) =>
      _exec.queryMap(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        whereArgs: whereArgs,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _exec.updateMap(table, values, where: where, whereArgs: whereArgs);

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) =>
      _exec.deleteMap(table, where: where, whereArgs: whereArgs);
}

class _PyDatabase extends Fake implements Database {
  _PyDatabase(this._exec);

  final _PyExecutor _exec;

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _exec.executeSql(sql, arguments);

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) =>
      _exec.rawQuerySql(sql, arguments);

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) =>
      _exec.rawInsertSql(sql, arguments);

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) =>
      _exec.rawUpdateSql(sql, arguments);

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) =>
      _exec.rawUpdateSql(sql, arguments);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _exec.insertMap(table, values, conflictAlgorithm: conflictAlgorithm);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) =>
      _exec.queryMap(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        whereArgs: whereArgs,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _exec.updateMap(table, values, where: where, whereArgs: whereArgs);

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) =>
      _exec.deleteMap(table, where: where, whereArgs: whereArgs);

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    await _exec.executeSql('BEGIN');
    try {
      final result = await action(_PyTransaction(_exec));
      await _exec.executeSql('COMMIT');
      return result;
    } catch (_) {
      await _exec.executeSql('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    await _exec.client.call({'op': 'close', 'cid': _exec.cid});
  }
}

class _PyDatabaseFactory extends Fake implements DatabaseFactory {
  _PyDatabaseFactory(this.client);

  final _PythonSqliteClient client;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    final openRes = await client.call({'op': 'open', 'path': path});
    final cid = (openRes['cid'] as num).toInt();
    final db = _PyDatabase(_PyExecutor(client, cid));

    if (options?.onConfigure != null) {
      await options!.onConfigure!(db);
    }

    final rows = await db.rawQuery('PRAGMA user_version');
    final currentVersion = (rows.first['user_version'] as num?)?.toInt() ?? 0;
    final targetVersion = options?.version ?? 1;

    if (currentVersion == 0 && options?.onCreate != null) {
      await db.transaction((txn) async {
        // Run onCreate on db wrapper so same methods work identically.
      });
      await options!.onCreate!(db, targetVersion);
      await db.execute('PRAGMA user_version = $targetVersion');
    } else if (currentVersion > 0 &&
        currentVersion < targetVersion &&
        options?.onUpgrade != null) {
      await options!.onUpgrade!(db, currentVersion, targetVersion);
      await db.execute('PRAGMA user_version = $targetVersion');
    }
    return db;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _PythonSqliteClient pyClient;
  late _PyDatabaseFactory pyFactory;
  late Directory tempDir;

  setUpAll(() async {
    pyClient = await _PythonSqliteClient.start();
    pyFactory = _PyDatabaseFactory(pyClient);
  });

  tearDownAll(() async {
    await pyClient.shutdown();
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ethio_aac_phase2_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Phase 2: Database v9 -> v10 Migration, Backup & TileRepository', () {
    test('1. Backs up aac.db and migrates v9 custom tiles, images, audio, and PINs to v10 without loss', () async {
      final dbPath = p.join(tempDir.path, 'aac.db');

      // Seed a genuine v9 SQLite database containing custom caregiver words + PIN + layouts.
      final setupRes = await Process.run('python', [
        '-c',
        r'''
import sqlite3, sys
conn = sqlite3.connect(sys.argv[1])
c = conn.cursor()
c.execute("CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, slug TEXT UNIQUE, name_am TEXT NOT NULL, name_en TEXT NOT NULL, name_om TEXT, name_ti TEXT, color INTEGER NOT NULL, icon TEXT, sort_order INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE subcategories(id INTEGER PRIMARY KEY AUTOINCREMENT, category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE, slug TEXT NOT NULL, name_am TEXT NOT NULL, name_en TEXT, name_om TEXT, name_ti TEXT, icon TEXT, sort_order INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY AUTOINCREMENT, slug TEXT UNIQUE, category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE, subcategory_id INTEGER REFERENCES subcategories(id) ON DELETE SET NULL, label_am TEXT NOT NULL, label_en TEXT, label_om TEXT, label_ti TEXT, symbol_path TEXT, audio_path TEXT, tts_text TEXT, word_type TEXT, grammar_role TEXT, person_gender TEXT, semantic_tags TEXT, accepts_tags TEXT, has_related INTEGER NOT NULL DEFAULT 0, related_json TEXT, is_custom INTEGER NOT NULL DEFAULT 0, is_quick_access INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 0, position INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE user_layouts(tile_id INTEGER PRIMARY KEY, position INTEGER NOT NULL)")
c.execute("CREATE TABLE saved_sentences(id INTEGER PRIMARY KEY AUTOINCREMENT, tile_ids TEXT NOT NULL, sentence_text TEXT NOT NULL, created_at INTEGER NOT NULL)")
c.execute("CREATE TABLE settings(name TEXT PRIMARY KEY, value TEXT NOT NULL)")
c.execute("CREATE TABLE word_transitions(prev2 TEXT NOT NULL, prev1 TEXT NOT NULL, next_label TEXT NOT NULL, count INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (prev2, prev1, next_label))")

c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (1, 'home', 'መነሻ', 'Home', 1, 0)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (2, 'food', 'ምግብ', 'Food', 2, 1)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (3, 'people', 'ሰዎች', 'People', 3, 2)")

c.execute("INSERT INTO items(id, category_id, label_am, label_en, symbol_path, audio_path, word_type, is_custom, sort_order, position) VALUES (901, 2, 'ኩኪስ', 'Cookie', '/custom/cookie.png', '/custom/cookie.m4a', 'food', 1, 0, 0)")
c.execute("INSERT INTO items(id, category_id, label_am, label_en, symbol_path, audio_path, word_type, is_custom, sort_order, position) VALUES (902, 3, 'አባባ', 'Grandpa Ali', '/custom/ali.png', '/custom/ali.m4a', 'person', 1, 1, 1)")
c.execute("INSERT INTO user_layouts(tile_id, position) VALUES (901, 7)")
c.execute("INSERT INTO saved_sentences(tile_ids, sentence_text, created_at) VALUES ('[901]', 'ኩኪስ', 1700000000)")
c.execute("INSERT INTO settings(name, value) VALUES ('seed_version', '20'), ('edit_pin', '1357'), ('app_language', 'en')")
c.execute("PRAGMA user_version = 9")
conn.commit()
conn.close()
''',
        dbPath,
      ]);
      expect(setupRes.exitCode, 0, reason: setupRes.stderr.toString());

      // Open and migrate v9 -> v10.
      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => db.close());

      // 1) Pre-migration backup exists and preserves v9 header.
      final bakFile = File('$dbPath.v9.bak');
      expect(bakFile.existsSync(), isTrue);
      final bakHeader = bakFile.openSync()..setPositionSync(60);
      final bakVersion = ByteData.sublistView(bakHeader.readSync(4)).getUint32(0);
      bakHeader.closeSync();
      expect(bakVersion, 9);

      // 2) Migrated database has current schema version and updated seed_version 23.
      final uvRows = await db.rawQuery('PRAGMA user_version');
      expect((uvRows.first['user_version'] as num).toInt(), kCurrentDatabaseVersion);

      final repo = SqliteRepository(db);
      expect(await repo.getSetting('seed_version'), '23');
      expect(await repo.getSetting('edit_pin'), '1357');

      // 3) Custom caregiver tiles survived intact with migrated communicator metadata.
      final custom1 = await repo.getItem(901);
      final custom2 = await repo.getItem(902);
      expect(custom1, isNotNull);
      expect(custom1!.isCustom, isTrue);
      expect(custom1.labelEn, 'Cookie');
      expect(custom1.effectiveImagePath, '/custom/cookie.png');
      expect(custom1.audioAm, '/custom/cookie.m4a');
      expect(custom1.audioEn, '/custom/cookie.m4a');
      expect(custom1.communicatorCategory, 'requests_food');
      expect(custom1.templateType, 'request');
      expect(custom1.position, 7);

      expect(custom2, isNotNull);
      expect(custom2!.communicatorCategory, 'people');
      expect(custom2.templateType, 'request');

      // 4) Seeded items all loaded with new grammar columns & saved sentences intact.
      final all = await repo.allItems();
      expect(all.where((i) => !i.isCustom).length, 306);
      expect(all.where((i) => i.isCustom).length, 2);
      final saved = await repo.getSavedSentences();
      expect(saved.single.sentenceText, 'ኩኪስ');
    });

    test('2. 4-language custom words CRUD, validation, fallback display, and safe media deletion', () async {
      final dbPath = p.join(tempDir.path, 'aac_custom.db');
      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => db.close());

      final repo = SqliteRepository(db);
      final tileRepo = TileRepository(repository: repo);

      // Empty labels rejected cleanly.
      expect(
        () => tileRepo.addCustomWord(
          const CustomWordInput(
            labelEn: '   ',
            communicatorCategory: 'things',
            templateType: 'request',
          ),
        ),
        throwsArgumentError,
      );

      // A word that belongs to a My Tiles folder stays out of the built-in hubs.
      final responsesBefore =
          (await tileRepo.getTilesForCategory('responses')).length;
      final folderId = await repo.saveFolder(
        const CommunicationFolder(nameAm: 'የእኔ', createdAt: 0),
      );
      for (final category in ['responses', kOwnPageCategory]) {
        final id = await tileRepo.addCustomWord(CustomWordInput(
          labelAm: 'ኳስ',
          labelEn: 'ኳስ',
          labelOm: 'ኳስ',
          labelTi: 'ኳስ',
          sentenceOverrideAm: 'ኳስ',
          sentenceOverrideEn: 'ኳስ',
          sentenceOverrideOm: 'ኳስ',
          sentenceOverrideTi: 'ኳስ',
          communicatorCategory: category,
          templateType: 'response',
        ));
        await repo.addTileToFolder(folderId, 'custom:$id');
        expect((await tileRepo.getTilesForCategory('responses')).length,
            responsesBefore);
        final objects = await tileRepo.getTilesForIntentionCategory(
            CommunicationIntention.request, 'objects');
        expect(objects.any((t) => t.customId == id), isFalse);
        expect((await tileRepo.getTilesForFolder(folderId)).single.customId, id);
        await tileRepo.deleteCustomWord(id);
      }

      final customImg = File(p.join(tempDir.path, 'teddy.png'))
        ..writeAsBytesSync([1, 2, 3, 4]);
      final customAudioEn = File(p.join(tempDir.path, 'teddy_en.m4a'))
        ..writeAsBytesSync([5, 6, 7]);
      final customAudioTi = File(p.join(tempDir.path, 'teddy_ti.m4a'))
        ..writeAsBytesSync([8, 9, 10]);

      // Add a word in English and Tigrigna only (missing Amharic/Oromo).
      final customId = await tileRepo.addCustomWord(
        CustomWordInput(
          labelEn: 'Teddy Bear',
          labelTi: 'ቴዲ ድብ',
          imagePath: customImg.path,
          audioEn: customAudioEn.path,
          audioTi: customAudioTi.path,
          communicatorCategory: 'things',
          templateType: 'request',
          articleEn: 'a',
          sentenceOverrideTi: 'ቴዲ ድብ ይደሊ።',
        ),
      );

      final thingsTiles = await tileRepo.getTilesForCategory('things');
      // Custom word lands at the end of Things (after the 65 seeded Things items).
      expect(thingsTiles.length, 66);
      final customTile = thingsTiles.last;
      expect(customTile.customId, customId);
      expect(customTile.displayLabel('en'), 'Teddy Bear');
      expect(customTile.displayLabel('ti'), 'ቴዲ ድብ');
      // Missing Oromo falls back to first available non-empty label and flags translation needed.
      expect(customTile.needsTranslation('om'), isTrue);
      expect(customTile.displayLabel('om'), 'Teddy Bear');
      expect(customTile.hasRecordingFor('en'), isTrue);
      expect(customTile.hasRecordingFor('ti'), isTrue);
      expect(customTile.hasRecordingFor('om'), isFalse);
      expect(customTile.articleFor('en'), 'a');
      expect(customTile.sentenceOverrideFor('ti'), 'ቴዲ ድብ ይደሊ።');

      // Edit custom word to add Oromo label.
      await tileRepo.updateCustomWord(
        customId,
        CustomWordInput(
          labelEn: 'Teddy Bear',
          labelOm: 'Teedii',
          labelTi: 'ቴዲ ድብ',
          imagePath: customImg.path,
          audioEn: customAudioEn.path,
          audioTi: customAudioTi.path,
          communicatorCategory: 'things',
          templateType: 'request',
          articleEn: 'a',
        ),
      );
      final editedTile = await tileRepo.getTileByKey('custom:$customId');
      expect(editedTile!.needsTranslation('om'), isFalse);
      expect(editedTile.displayLabel('om'), 'Teedii');

      // Toggle favorite + record recent + delete cleanly removes local media files only.
      expect(await tileRepo.toggleFavorite('custom:$customId'), isTrue);
      await tileRepo.recordRecent('custom:$customId', spokenText: 'I want a Teddy Bear.');
      expect((await tileRepo.getFavoriteTiles()).length, 1);
      expect((await tileRepo.getRecentTiles()).length, 1);

      await tileRepo.deleteCustomWord(customId, deleteMediaFiles: true);
      expect(customImg.existsSync(), isFalse);
      expect(customAudioEn.existsSync(), isFalse);
      expect(customAudioTi.existsSync(), isFalse);
      expect(await tileRepo.getFavoriteTiles(), isEmpty);
      expect(await tileRepo.getRecentTiles(), isEmpty);

      // Verify deleting a custom item that reuses an asset path NEVER deletes assets/.
      final assetReuseId = await tileRepo.addCustomWord(
        const CustomWordInput(
          labelEn: 'Cold Water',
          imagePath: 'symbols/water.png',
          audioEn: 'audio/en/water.mp3',
          communicatorCategory: 'requests_drink',
          templateType: 'request',
        ),
      );
      await tileRepo.deleteCustomWord(assetReuseId, deleteMediaFiles: true);
      expect(File('assets/symbols/water.png').existsSync(), isTrue);
      expect(File('assets/audio/en/water.mp3').existsSync(), isTrue);
    });

    test('3. TileRepository loads fixed Home, Requests, Bottom Bar, Favorites, Recent, Hide/Reorder, and Backup', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final tileRepo = TileRepository(repository: repo);

      final homeCats = await tileRepo.getHomeCategories();
      expect(homeCats.length, 13);
      expect(
        homeCats.map((c) => c.slug).toList(),
        [
          'sent_requests',
          'sent_action_place_requests',
          'sent_questions',
          'sent_pain_help',
          'sent_feelings',
          'sent_likes',
          'sent_observations',
          'sent_past_actions',
          'sent_greetings_responses',
          'words',
          'actions',
          'phrases',
          'favorites',
        ],
      );

      final wordsCats = await tileRepo.getWordsCategories();
      expect(wordsCats.length, 11);
      expect(
        wordsCats.map((c) => c.slug).toList(),
        [
          'responses',
          'requests',
          'feelings',
          'people',
          'places',
          'things',
          'actions',
          'requests_food',
          'requests_drink',
          'requests_pain',
          'requests_help',
        ],
      );

      final reqSubs = await tileRepo.getRequestsSubtiles();
      expect(reqSubs.length, 9);
      expect(
        reqSubs.map((c) => c.slug).toList(),
        [
          'requests_food',
          'requests_drink',
          'requests_toilet',
          'requests_help',
          'requests_play',
          'requests_pain',
          'requests_break',
          'requests_animals',
          'requests_objects',
        ],
      );

      final barTiles = await tileRepo.getFixedBottomBarTiles();
      expect(barTiles.map((t) => t.displayLabel('en')).toList(), ['Yes', 'No', 'Help me']);

      // Category counts & fixed priority ordering
      final responses = await tileRepo.getTilesForCategory('responses');
      expect(responses.take(6).map((t) => t.displayLabel('en')).toList(), [
        'Yes',
        'No',
        'Thank you',
        'Stop',
        'OK',
        'It is',
      ]);
      expect((await tileRepo.getTilesForCategory('requests_food')).length, 29);
      expect((await tileRepo.getTilesForCategory('requests_drink')).length, 8);
      expect((await tileRepo.getTilesForCategory('feelings')).length, 21);
      expect((await tileRepo.getTilesForCategory('people')).length, 31);
      expect((await tileRepo.getTilesForCategory('places')).length, 28);
      expect((await tileRepo.getTilesForCategory('things')).length, 65);
      expect((await tileRepo.getTilesForCategory('requests_animals')).length, 27);
      expect((await tileRepo.getTilesForCategory('requests_objects')).length, 38);
      expect((await tileRepo.getTilesForCategory('actions')).length, 48);
      expect((await tileRepo.getTilesForCategory('requests_pain')).length, 28);

      // Hide & reorder
      await tileRepo.setTileHidden('home.yes', true, categorySlug: 'responses');
      final visibleResponses = await tileRepo.getTilesForCategory('responses');
      expect(visibleResponses.any((t) => t.tileKey == 'home.yes'), isFalse);
      await tileRepo.setTileHidden('home.yes', false, categorySlug: 'responses');

      await tileRepo.reorderCategoryTiles('requests_drink', ['food.tea', 'food.water']);
      final drinks = await tileRepo.getTilesForCategory('requests_drink');
      expect(drinks[0].tileKey, 'food.tea');
      expect(drinks[1].tileKey, 'food.water');

      // Reordering inside a secondary Requests folder keeps Home > Things intact
      await tileRepo.reorderCategoryTiles('requests_animals', ['animals.cat', 'animals.dog']);
      final animals = await tileRepo.getTilesForCategory('requests_animals');
      expect(animals[0].tileKey, 'animals.cat');
      expect(animals[1].tileKey, 'animals.dog');
      expect((await tileRepo.getTilesForCategory('things')).length, 65);

      // Favorites + Recent + Backup round-trip
      await tileRepo.toggleFavorite('food.water');
      await tileRepo.recordRecent('food.water', spokenText: 'I want water.');
      final backup = await repo.exportBackup();
      expect(backup['version'], 1);

      final restoredRepo = await InMemoryRepository.loadFromSeed();
      await restoredRepo.importBackup(backup);
      final restoredTileRepo = TileRepository(repository: restoredRepo);
      expect((await restoredTileRepo.getFavoriteTiles()).single.tileKey, 'food.water');
      expect((await restoredTileRepo.getRecentTiles()).single.tileKey, 'food.water');
    });

    test('4. Sentence hubs partition all bundled sentences across the 9 categories', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final tileRepo = TileRepository(repository: repo);

      final allPhrases = await tileRepo.getBundledPhraseTiles();
      expect(allPhrases.length, greaterThan(800));

      int totalClassified = 0;
      for (final slug in TileRepository.sentenceHubSlugs) {
        final hubTiles = await tileRepo.getBundledPhraseTiles(topic: slug);
        expect(hubTiles, isNotEmpty, reason: 'Sentence hub $slug should be non-empty');
        totalClassified += hubTiles.length;
      }
      expect(totalClassified, allPhrases.length);
    });
  });
}
