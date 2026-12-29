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
      await db.execute('BEGIN');
      try {
        await options!.onCreate!(db, targetVersion);
        await db.execute('PRAGMA user_version = $targetVersion');
        await db.execute('COMMIT');
      } catch (_) {
        await db.execute('ROLLBACK');
        await db.close();
        rethrow;
      }
    } else if (currentVersion > 0 &&
        currentVersion < targetVersion &&
        options?.onUpgrade != null) {
      await db.execute('BEGIN');
      try {
        await options!.onUpgrade!(db, currentVersion, targetVersion);
        await db.execute('PRAGMA user_version = $targetVersion');
        await db.execute('COMMIT');
      } catch (_) {
        await db.execute('ROLLBACK');
        await db.close();
        rethrow;
      }
    }
    return db;
  }
}

Future<void> _createV10SeededDatabase(String dbPath) async {
  final res = await Process.run('python', [
    '-c',
    r'''
import json, sqlite3, sys
conn = sqlite3.connect(sys.argv[1])
c = conn.cursor()
c.execute("CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, slug TEXT UNIQUE, name_am TEXT NOT NULL, name_en TEXT NOT NULL, name_om TEXT, name_ti TEXT, color INTEGER NOT NULL, icon TEXT, sort_order INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE subcategories(id INTEGER PRIMARY KEY AUTOINCREMENT, category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE, slug TEXT NOT NULL, name_am TEXT NOT NULL, name_en TEXT, name_om TEXT, name_ti TEXT, icon TEXT, sort_order INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY AUTOINCREMENT, slug TEXT UNIQUE, category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE CASCADE, subcategory_id INTEGER REFERENCES subcategories(id) ON DELETE SET NULL, label_am TEXT NOT NULL, label_en TEXT, label_om TEXT, label_ti TEXT, symbol_path TEXT, audio_path TEXT, tts_text TEXT, word_type TEXT, grammar_role TEXT, person_gender TEXT, semantic_tags TEXT, accepts_tags TEXT, has_related INTEGER NOT NULL DEFAULT 0, related_json TEXT, is_custom INTEGER NOT NULL DEFAULT 0, is_quick_access INTEGER NOT NULL DEFAULT 0, sort_order INTEGER NOT NULL DEFAULT 0, position INTEGER NOT NULL DEFAULT 0, article_en TEXT NOT NULL DEFAULT '', article_am TEXT NOT NULL DEFAULT '', article_om TEXT NOT NULL DEFAULT '', article_ti TEXT NOT NULL DEFAULT '', is_plural_en INTEGER NOT NULL DEFAULT 0, is_plural_am INTEGER NOT NULL DEFAULT 0, is_plural_om INTEGER NOT NULL DEFAULT 0, is_plural_ti INTEGER NOT NULL DEFAULT 0, sentence_override_en TEXT, sentence_override_am TEXT, sentence_override_om TEXT, sentence_override_ti TEXT, audio_en TEXT, audio_am TEXT, audio_om TEXT, audio_ti TEXT, image_path TEXT, communicator_category TEXT, also_in_categories TEXT, template_type TEXT, is_hidden INTEGER NOT NULL DEFAULT 0, placeholder_symbol INTEGER NOT NULL DEFAULT 0, needs_native_review INTEGER NOT NULL DEFAULT 0)")
c.execute("CREATE TABLE user_layouts(tile_id INTEGER PRIMARY KEY, position INTEGER NOT NULL)")
c.execute("CREATE TABLE saved_sentences(id INTEGER PRIMARY KEY AUTOINCREMENT, tile_ids TEXT NOT NULL, sentence_text TEXT NOT NULL, created_at INTEGER NOT NULL)")
c.execute("CREATE TABLE settings(name TEXT PRIMARY KEY, value TEXT NOT NULL)")
c.execute("CREATE TABLE word_transitions(prev2 TEXT NOT NULL, prev1 TEXT NOT NULL, next_label TEXT NOT NULL, count INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (prev2, prev1, next_label))")
c.execute("CREATE TABLE favorites(tile_key TEXT PRIMARY KEY, sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)")
c.execute("CREATE TABLE recent_tiles(tile_key TEXT PRIMARY KEY, spoken_text TEXT, use_count INTEGER NOT NULL DEFAULT 1, used_at INTEGER NOT NULL)")
c.execute("CREATE TABLE communicator_tile_prefs(tile_key TEXT PRIMARY KEY, communicator_category TEXT, custom_position INTEGER, is_hidden INTEGER NOT NULL DEFAULT 0)")

c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (1, 'objects', 'ነገሮች', 'Objects', 4278223759, 0)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (2, 'food', 'ምግብ', 'Food', 4281236786, 1)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (3, 'feelings', 'ስሜቶች', 'Feelings', 4294551589, 2)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (4, 'people', 'ሰዎች', 'People', 4290910299, 3)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (5, 'animals', 'እንስሳት', 'Animals', 4293284096, 4)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (6, 'places', 'ቦታዎች', 'Places', 4293284096, 5)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (7, 'body', 'ሰውነት', 'Body Parts', 4291176488, 6)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (8, 'greetings', 'ሰላምታ', 'Greetings', 4279592384, 7)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (9, 'home', 'መነሻ', 'Home', 4282735204, 8)")
c.execute("INSERT INTO categories(id, slug, name_am, name_en, color, sort_order) VALUES (10, 'actions', 'ተግባራት', 'Actions', 4281236786, 9)")
c.execute("INSERT INTO items(id, slug, category_id, label_am, label_en, symbol_path, image_path, audio_path, audio_am, is_custom, communicator_category, template_type, sort_order, position) VALUES (501, NULL, 1, 'የእኔ ስልክ', 'My Tablet', '/custom/tablet.png', '/custom/tablet.png', '/custom/tablet.m4a', '/custom/tablet.m4a', 1, 'things', 'request', 0, 0)")
c.execute("INSERT INTO favorites(tile_key, sort_order, created_at) VALUES ('custom:501', 0, 1700000100)")
c.execute("INSERT INTO favorites(tile_key, sort_order, created_at) VALUES ('objects.phone', 1, 1700000200)")
c.execute("INSERT INTO recent_tiles(tile_key, spoken_text, use_count, used_at) VALUES ('objects.phone', 'ስልክ እፈልጋለሁ', 3, 1700000300)")
c.execute("INSERT INTO communicator_tile_prefs(tile_key, communicator_category, custom_position, is_hidden) VALUES ('objects.phone', 'things', 2, 0)")
overrides = json.dumps({"objects.phone": {"am": "ስልኬ"}})
c.execute("INSERT INTO settings(name, value) VALUES ('seed_version', '22'), ('edit_pin', '2468'), ('high_contrast', 'true'), ('text_size', '2'), ('app_language', 'am'), ('communicator_tile_overrides_v1', ?)", (overrides,))
c.execute("PRAGMA user_version = 10")
conn.commit()
conn.close()
''',
    dbPath,
  ]);
  expect(res.exitCode, 0, reason: res.stderr.toString());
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
    tempDir = Directory.systemTemp.createTempSync('ethio_aac_phase5_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Phase 5: SQLite v10 -> v11 Migration, Models, Integrity & Reuse', () {
    test('1-6. Migrates copy of v10 DB to v11 with .v10.bak backup, reopens cleanly, and preserves all data', () async {
      final origPath = p.join(tempDir.path, 'orig_aac.db');
      await _createV10SeededDatabase(origPath);

      // Work strictly on a separate copy so the original fixture remains untouched.
      final dbPath = p.join(tempDir.path, 'copy_aac.db');
      File(origPath).copySync(dbPath);

      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );

      // Backup file created with v10 header.
      final bakFile = File('$dbPath.v10.bak');
      expect(bakFile.existsSync(), isTrue);
      final bakHeader = bakFile.openSync()..setPositionSync(60);
      final bakVersion = ByteData.sublistView(bakHeader.readSync(4)).getUint32(0);
      bakHeader.closeSync();
      expect(bakVersion, 10);

      // Version upgraded to 11 & FK integrity clean.
      final uv = await db.rawQuery('PRAGMA user_version');
      expect((uv.first['user_version'] as num).toInt(), kCurrentDatabaseVersion);
      expect(kCurrentDatabaseVersion, 11);
      final fkViolations = await db.rawQuery('PRAGMA foreign_key_check');
      expect(fkViolations, isEmpty);

      final repo = SqliteRepository(db);
      final tileRepo = TileRepository(repository: repo);

      // Preserved custom item, Amharic text, asset paths, favorites, settings, overrides.
      final custom = await repo.getItem(501);
      expect(custom, isNotNull);
      expect(custom!.id, 501);
      expect(custom.isCustom, isTrue);
      expect(custom.labelAm, 'የእኔ ስልክ');
      expect(custom.effectiveImagePath, '/custom/tablet.png');
      expect(custom.audioAm, '/custom/tablet.m4a');

      final favs = await repo.getFavoriteKeys();
      expect(favs, ['custom:501', 'objects.phone']);
      final settings = await repo.loadSettings();
      expect(settings.highContrast, isTrue);
      expect(settings.textSize, 2);
      expect(await repo.getSetting('edit_pin'), '2468');
      final overrides = await tileRepo.getTileOverrides();
      expect(overrides['objects.phone']?.labelAm, 'ስልኬ');

      // Reopen migrated DB (idempotent; no duplicate intention_categories or item_categories).
      await db.close();
      final reopened = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => reopened.close());
      final reopenedRepo = SqliteRepository(reopened);

      final reqCats = await reopenedRepo.getCategoriesForIntention('request');
      final qCats = await reopenedRepo.getCategoriesForIntention('question');
      final prefCats = await reopenedRepo.getCategoriesForIntention('preference');
      expect(reqCats.map((c) => c.slug).toList(),
          ['food', 'people', 'animals', 'objects', 'places']);
      expect(qCats.map((c) => c.slug).toList(),
          ['feelings', 'food', 'people', 'animals', 'objects', 'places']);
      expect(prefCats.map((c) => c.slug).toList(),
          ['people', 'animals', 'objects', 'places', 'feelings']);

      final customCatIds = await reopenedRepo.getItemCategoryIds('custom:501');
      expect(customCatIds, hasLength(1));
    });

    test('7-10. Reuses item across intentions, manages context expressions, favorites, and folders safely', () async {
      final dbPath = p.join(tempDir.path, 'fresh_aac.db');
      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => db.close());

      final repo = SqliteRepository(db);
      final tileRepo = TileRepository(repository: repo);

      // 7) Reuse canonical objects.phone across Request, Question, and Preference without duplicating assets.
      final reqObj = await tileRepo.getTilesForIntentionCategory(
        CommunicationIntention.request,
        'objects',
      );
      final qObj = await tileRepo.getTilesForIntentionCategory(
        CommunicationIntention.question,
        'objects',
      );
      final prefObj = await tileRepo.getTilesForIntentionCategory(
        CommunicationIntention.preference,
        'objects',
      );
      final phoneReq = reqObj.firstWhere((t) => t.tileKey == 'objects.phone');
      final phoneQ = qObj.firstWhere((t) => t.tileKey == 'objects.phone');
      final phonePref = prefObj.firstWhere((t) => t.tileKey == 'objects.phone');
      expect(phoneReq.imagePath, 'symbols/phone.png');
      expect(phoneQ.imagePath, phoneReq.imagePath);
      expect(phonePref.audioFor('am'), phoneReq.audioFor('am'));

      // 8) Context expressions: save, retrieve, handle missing safely, delete.
      expect(
        await tileRepo.getContextExpressionFor('objects.phone', CommunicationIntention.question),
        isNull,
      );
      await repo.saveContextExpression(const ContextExpression(
        tileKey: 'objects.phone',
        intention: 'question',
        textAm: 'ስልክ የት ነው?',
        textEn: 'Where is the phone?',
        audioAm: 'audio/am/sent_test.mp3',
        isCustomOverride: true,
      ));
      await repo.saveContextExpression(const ContextExpression(
        tileKey: 'objects.phone',
        intention: 'preference',
        textAm: 'ስልክ እወዳለሁ',
        textEn: 'I love the phone',
      ));
      final qExpr = await tileRepo.getContextExpressionFor(
        'objects.phone',
        CommunicationIntention.question,
      );
      expect(qExpr, isNotNull);
      expect(qExpr!.textFor('am'), 'ስልክ የት ነው?');
      expect(qExpr.audioFor('am'), 'audio/am/sent_test.mp3');
      expect(await tileRepo.getContextExpressionsForTile('objects.phone'), hasLength(2));

      // 9) Favorites: add with defaultIntention, prevent duplicates, remove, persist.
      expect(
        await tileRepo.toggleFavorite('objects.phone', defaultIntention: CommunicationIntention.request),
        isTrue,
      );
      final favRecords = await tileRepo.getFavoriteRecords();
      expect(favRecords.where((f) => f.tileKey == 'objects.phone'), hasLength(1));
      expect(favRecords.first.defaultIntention, 'request');
      await expectLater(
        () => db.insert('favorites', {
          'tile_key': 'objects.phone',
          'sort_order': 0,
          'created_at': 123,
        }),
        throwsStateError,
      );
      expect(await tileRepo.toggleFavorite('objects.phone'), isFalse);
      expect(await repo.getFavoriteKeys(), isEmpty);

      // 10) Folders: create, rename, add items (no duplicates), reorder, remove, delete safely.
      final dummyAsset = File(p.join(tempDir.path, 'keep_asset.png'))..writeAsBytesSync([1, 2, 3]);
      final customId = await repo.saveCustomWord(CustomWordInput(
        labelAm: 'የኔ ፎቶ',
        labelEn: 'My Photo',
        imagePath: dummyAsset.path,
        communicatorCategory: 'things',
        templateType: 'request',
      ));
      final customKey = 'custom:$customId';

      final folderId = await repo.saveFolder(CommunicationFolder(
        nameAm: 'ዕለታዊ',
        nameEn: 'Daily',
        intention: 'request',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      await repo.saveFolder(CommunicationFolder(
        id: folderId,
        nameAm: 'ዕለታዊ ቃላት',
        nameEn: 'Daily Words',
        intention: 'request',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      final folders = await tileRepo.getFolders();
      expect(folders, hasLength(1));
      expect(folders.first.nameAm, 'ዕለታዊ ቃላት');

      await repo.addTileToFolder(folderId, 'objects.phone');
      await repo.addTileToFolder(folderId, 'objects.phone'); // duplicate ignored
      await repo.addTileToFolder(folderId, customKey);
      var folderTiles = await tileRepo.getTilesForFolder(folderId);
      expect(folderTiles.map((t) => t.tileKey).toList(), ['objects.phone', customKey]);

      await repo.reorderFolderTiles(folderId, [customKey, 'objects.phone']);
      folderTiles = await tileRepo.getTilesForFolder(folderId);
      expect(folderTiles.map((t) => t.tileKey).toList(), [customKey, 'objects.phone']);

      await repo.removeTileFromFolder(folderId, 'objects.phone');
      expect((await repo.getFolderItems(folderId)).map((e) => e.tileKey).toList(), [customKey]);

      // Deleting folder removes folder_items only; items & physical file remain intact.
      await repo.deleteFolder(folderId);
      expect(await tileRepo.getFolders(), isEmpty);
      expect(await repo.getFolderItems(folderId), isEmpty);
      expect(await repo.getItem(customId), isNotNull);
      expect(dummyAsset.existsSync(), isTrue);
    });

    test('A tile added by one account is not in another account on the phone',
        () async {
      Future<SqliteRepository> open(String name) async {
        final db = await openAppDatabase(
          dbPathOverride: p.join(tempDir.path, name),
          factoryOverride: pyFactory,
        );
        addTearDown(() async => db.close());
        return SqliteRepository(db);
      }

      Future<List<String>> custom(Repository r) async => [
            for (final i in await r.allItems())
              if (i.isCustom) i.labelAm
          ];

      final a = await open('aac.db');
      await a.saveCustomWord(const CustomWordInput(
        labelAm: 'የኔ ቃል',
        labelEn: 'My word',
        communicatorCategory: 'responses',
        templateType: 'response',
      ));
      final b = await open('aac_AC_B.db');
      expect(await custom(a), ['የኔ ቃል']);
      expect(await custom(b), isEmpty);
      expect((await b.allItems()).length, greaterThan(300));
    });

    test('11. Rejects invalid foreign keys and invalid intention CHECK constraints', () async {
      final dbPath = p.join(tempDir.path, 'constraints_aac.db');
      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => db.close());

      // Invalid folder_id FK on folder_items
      await expectLater(
        () => db.insert('folder_items', {
          'folder_id': 99999,
          'tile_key': 'objects.phone',
          'sort_order': 0,
          'added_at': 1,
        }),
        throwsStateError,
      );

      // Invalid category_id FK on item_categories
      await expectLater(
        () => db.insert('item_categories', {
          'tile_key': 'objects.phone',
          'category_id': 99999,
          'sort_order': 0,
        }),
        throwsStateError,
      );

      // Invalid intention CHECK constraint
      await expectLater(
        () => db.insert('item_context_expressions', {
          'tile_key': 'objects.phone',
          'intention': 'invalid_intent',
          'text_am': 'x',
        }),
        throwsStateError,
      );
    });

    test('12. Interrupted migration rolls back cleanly to v10 and succeeds on retry', () async {
      final dbPath = p.join(tempDir.path, 'interrupted_aac.db');
      await _createV10SeededDatabase(dbPath);

      // Simulate an interrupted v10 -> v11 upgrade using pyFactory transaction wrapper.
      await expectLater(
        () => pyFactory.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: kCurrentDatabaseVersion,
            onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            onUpgrade: (db, oldVersion, newVersion) async {
              await db.execute('''
                CREATE TABLE IF NOT EXISTS folders(
                  id INTEGER PRIMARY KEY AUTOINCREMENT,
                  name_am TEXT NOT NULL,
                  created_at INTEGER NOT NULL
                )''');
              throw StateError('Simulated power loss mid-migration');
            },
          ),
        ),
        throwsStateError,
      );

      // Now open normally with openAppDatabase -> must still be v10 before open,
      // then cleanly migrate to v11 with all data intact.
      final db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async => db.close());

      final uv = await db.rawQuery('PRAGMA user_version');
      expect((uv.first['user_version'] as num).toInt(), 11);
      final repo = SqliteRepository(db);
      final custom = await repo.getItem(501);
      expect(custom?.labelAm, 'የእኔ ስልክ');
      expect(await repo.getCategoriesForIntention('request'), hasLength(5));
    });

    test('InMemoryRepository parity & v2 backup export/import round-trip', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final tileRepo = TileRepository(repository: repo);

      expect(await tileRepo.getCategoriesForIntention(CommunicationIntention.request), hasLength(5));
      expect(await tileRepo.getCategoriesForIntention(CommunicationIntention.question), hasLength(6));
      expect(await tileRepo.getCategoriesForIntention(CommunicationIntention.preference), hasLength(5));

      final folderId = await repo.saveFolder(const CommunicationFolder(
        nameAm: 'ቤት',
        nameEn: 'Home',
        createdAt: 1000,
      ));
      await repo.addTileToFolder(folderId, 'objects.phone');
      await repo.saveContextExpression(const ContextExpression(
        tileKey: 'objects.phone',
        intention: 'preference',
        textAm: 'ስልክ እወዳለሁ',
      ));
      await tileRepo.toggleFavorite('objects.phone', defaultIntention: CommunicationIntention.preference);

      final backup = await repo.exportBackup();
      expect(backup['version'], 1);

      final fresh = await InMemoryRepository.loadFromSeed();
      await fresh.importBackup(backup);
      final freshFolders = await fresh.getFolders();
      expect(freshFolders, hasLength(1));
      expect(freshFolders.first.nameAm, 'ቤት');
      expect((await fresh.getFolderItems(freshFolders.first.id!)).map((e) => e.tileKey), ['objects.phone']);
      expect((await fresh.getContextExpression('objects.phone', 'preference'))?.textAm, 'ስልክ እወዳለሁ');
      expect((await fresh.getFavoriteRecords()).first.defaultIntention, 'preference');
    });
  });
}
