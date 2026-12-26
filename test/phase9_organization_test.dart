import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/database.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    final sql =
        'INSERT ${conflictClause}INTO $table ($cols) VALUES ($placeholders)';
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
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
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
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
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

class _RecordingAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedSources = <String>[];
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setAudioContext(AudioContext ctx) async {}

  @override
  Future<void> stop() async {
    _stateController.add(PlayerState.stopped);
  }

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    final path = switch (source) {
      AssetSource(:final path) => path,
      DeviceFileSource(:final path) => path,
      _ => source.toString(),
    };
    playedSources.add(path);
    _stateController.add(PlayerState.playing);
    scheduleMicrotask(() {
      _stateController.add(PlayerState.completed);
      _completeController.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }
}

class _FakeTtsService implements TtsService {
  final List<String> spokenTexts = <String>[];
  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _omNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _tiNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) => switch (language) {
        'en' => englishStatusNotifier,
        'om' => _omNotifier,
        'ti' => _tiNotifier,
        _ => statusNotifier,
      };

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spokenTexts.add(text);
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    _omNotifier.dispose();
    _tiNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

Future<void> _pumpLoaded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 250));
}

Widget _buildApp({
  required Repository repo,
  required TileRepository tileRepo,
  AppSettings settings = const AppSettings(language: 'am'),
  _RecordingAudioPlayer? playerOut,
  _FakeTtsService? ttsOut,
}) {
  final player = playerOut ?? _RecordingAudioPlayer();
  final tts = ttsOut ?? _FakeTtsService();
  final registry = AssetRegistry(
    preloadedAssetPaths: const <String>{
      'symbols/phone.png',
      'symbols/water.png',
      'symbols/hello.png',
      'symbols/all_core.png',
      'audio/am/water.mp3',
      'audio/am/hello.mp3',
      'audio/am/sent_7b0aa215.mp3',
    },
  );
  final audio = AudioService(
    player: player,
    ttsService: tts,
    assetRegistry: registry,
  )..language = settings.resolvedLanguage;
  final speech = CommunicatorSpeechService(audioService: audio)
    ..language = settings.resolvedLanguage;

  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      tileRepositoryProvider.overrideWithValue(tileRepo),
      initialSettingsProvider.overrideWithValue(settings),
      assetRegistryProvider.overrideWithValue(registry),
      ttsServiceProvider.overrideWithValue(tts),
      audioServiceProvider.overrideWithValue(audio),
      communicatorSpeechServiceProvider.overrideWithValue(speech),
    ],
    child: const MaterialApp(
      home: CommunicatorScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 9: Favorites, Offline Search & Folder Organization (SQLite)', () {
    late _PythonSqliteClient pyClient;
    late _PyDatabaseFactory pyFactory;

    setUpAll(() async {
      pyClient = await _PythonSqliteClient.start();
      pyFactory = _PyDatabaseFactory(pyClient);
    });

    tearDownAll(() async {
      await pyClient.shutdown();
    });

    test('1. SQLite persistence across restart: Favorites (no duplicates), Offline Amharic/Category/Context Search, and Safe Folders', () async {
      final dir = await Directory.systemTemp.createTemp('aac_phase9_db_');
      final dbPath = p.join(dir.path, 'aac_p9.db');

      var db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      addTearDown(() async {
        try {
          await db.close();
        } catch (_) {}
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      var repo = SqliteRepository(db);
      var tileRepo = TileRepository(repository: repo);
      await tileRepo.preload();

      // Favorites: add with intention, verify PRIMARY KEY prevents duplicates
      await repo.toggleFavoriteKey('food.water', defaultIntention: 'request');
      await expectLater(
        () => db.insert('favorites', {
          'tile_key': 'food.water',
          'default_intention': 'question',
          'sort_order': 0,
          'created_at': 123,
        }),
        throwsStateError,
      );

      // Context expression + Offline search (Amharic partial, category name, context expression, empty)
      await repo.saveContextExpression(
        const ContextExpression(
          tileKey: 'objects.phone',
          intention: 'question',
          textAm: 'ስልኩ የት ነው?',
        ),
      );

      final amExact = await tileRepo.searchOffline('ውሃ');
      expect(amExact.items.any((t) => t.tileKey == 'food.water'), isTrue);

      final amPartial = await tileRepo.searchOffline('እንጀ');
      expect(amPartial.items.any((t) => t.tileKey == 'food.injera'), isTrue);

      final catMatchAm = await tileRepo.searchOffline('ምግብ');
      expect(catMatchAm.matchedCategories.any((c) => c.slug == 'food'), isTrue);
      expect(catMatchAm.items.any((t) => t.tileKey == 'food.water'), isTrue);

      final ctxMatch = await tileRepo.searchOffline('ስልኩ የት');
      expect(ctxMatch.items.any((t) => t.tileKey == 'objects.phone'), isTrue);

      final emptyMatch = await tileRepo.searchOffline('ዘዘዘ_የለም');
      expect(emptyMatch.isEmpty, isTrue);

      // Folders: create two folders, rename one, reuse objects.phone in both without duplicating items
      final f1Id = await repo.saveFolder(
        const CommunicationFolder(
          nameAm: 'ጠዋት',
          nameEn: 'Morning',
          iconPath: 'symbols/hello.png',
          createdAt: 1000,
        ),
      );
      final f2Id = await repo.saveFolder(
        const CommunicationFolder(
          nameAm: 'ቤት',
          nameEn: 'Home',
          iconPath: 'symbols/all_core.png',
          createdAt: 1001,
        ),
      );
      await repo.saveFolder(
        CommunicationFolder(
          id: f1Id,
          nameAm: 'የጠዋት ቃላት',
          nameEn: 'Morning Words',
          iconPath: 'symbols/hello.png',
          createdAt: 1000,
        ),
      );
      await repo.addTileToFolder(f1Id, 'objects.phone');
      await repo.addTileToFolder(f1Id, 'food.water');
      await repo.addTileToFolder(f2Id, 'objects.phone');

      // Reopen SQLite database to verify full persistence after app restart
      await db.close();
      db = await openAppDatabase(
        dbPathOverride: dbPath,
        factoryOverride: pyFactory,
      );
      repo = SqliteRepository(db);
      tileRepo = TileRepository(repository: repo);
      await tileRepo.preload();

      final favRecords = await repo.getFavoriteRecords();
      expect(favRecords.map((r) => r.tileKey), contains('food.water'));
      expect(
        favRecords.firstWhere((r) => r.tileKey == 'food.water').defaultIntention,
        'request',
      );

      final foldersAfterRestart = await repo.getFolders();
      final f1After = foldersAfterRestart.firstWhere((f) => f.id == f1Id);
      expect(f1After.nameAm, 'የጠዋት ቃላት');

      final f1Tiles = await tileRepo.getTilesForFolder(f1Id);
      final f2Tiles = await tileRepo.getTilesForFolder(f2Id);
      expect(f1Tiles.map((t) => t.tileKey), containsAll(['objects.phone', 'food.water']));
      expect(f2Tiles.map((t) => t.tileKey), contains('objects.phone'));

      // Remove objects.phone from f1, then delete f2 -> objects.phone & physical assets intact!
      await repo.removeTileFromFolder(f1Id, 'objects.phone');
      await repo.deleteFolder(f2Id);

      expect(
        (await tileRepo.getTilesForFolder(f1Id)).map((t) => t.tileKey),
        isNot(contains('objects.phone')),
      );
      expect(await tileRepo.getTileByKey('objects.phone'), isNotNull);
      expect(File('assets/symbols/phone.png').existsSync(), isTrue);

      await db.close();
    });
  });

  group('Phase 9: Favorites, Offline Search & Folder Organization (UI)', () {
    testWidgets('2. Favorites across intentions, immediate UI sync, restart reload & message selection', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final player = _RecordingAudioPlayer();

      await tester.pumpWidget(
        _buildApp(repo: repo, tileRepo: tileRepo, playerOut: player),
      );
      await _pumpLoaded(tester);

      // Favorite an item from Greeting intention
      await tester.tap(find.byKey(const Key('hub_tile_greeting')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('fav_btn_greetings.hello')));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Favorite an item from Request -> Food intention
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_food')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('fav_btn_food.water')));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Open Favorites from Main Hub -> verify both favorites appear
      await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await tester.tap(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_favorites')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_greetings.hello')), findsOneWidget);
      expect(find.byKey(const Key('item_tile_food.water')), findsOneWidget);

      // Tap favorite -> adds Amharic contextual expression to message bar
      await tester.tap(find.byKey(const Key('item_tile_food.water')));
      await _pumpLoaded(tester);
      final barText = tester
          .widget<Text>(find.byKey(const Key('sentence_popup_text')))
          .data;
      await tester.tap(find.byKey(const Key('sentence_popup_close')));
      await _pumpLoaded(tester);
      expect(barText, 'ውሃ እፈልጋለሁ');

      // Remove one favorite inside Favorites -> immediate UI removal
      await tester.tap(find.byKey(const Key('fav_btn_greetings.hello')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_greetings.hello')), findsNothing);
      expect(find.byKey(const Key('item_tile_food.water')), findsOneWidget);

      // Simulated restart: fresh ProviderScope reading same repository still has food.water
      final tileRepoRestarted = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepoRestarted.preload());
      await tester.pumpWidget(
        _buildApp(repo: repo, tileRepo: tileRepoRestarted),
      );
      await _pumpLoaded(tester);
      await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await tester.tap(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_favorites')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_food.water')), findsOneWidget);
    });

    testWidgets('3. Offline Search: Amharic partial match, category match, empty state & selection into Message Bar', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final player = _RecordingAudioPlayer();
      final tts = _FakeTtsService();

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          playerOut: player,
          ttsOut: tts,
        ),
      );
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('communicator_open_search_btn')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('offline_search_view')), findsOneWidget);
      expect(find.byKey(const Key('offline_search_prompt_text')), findsOneWidget);

      // No match shows accessible empty state
      await tester.enterText(
        find.byKey(const Key('offline_search_input')),
        'ዘዘዘ_የለም',
      );
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('offline_search_empty_text')), findsOneWidget);

      // Category search in Amharic ('ምግብ') surfaces matched category chip + items
      await tester.enterText(find.byKey(const Key('offline_search_input')), 'ምግብ');
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('search_matched_cat_food')), findsOneWidget);
      expect(find.byKey(const Key('offline_search_results_grid')), findsOneWidget);

      // Amharic word search ('ውሃ') -> tap result builds message & plays audio/speech
      await tester.enterText(find.byKey(const Key('offline_search_input')), 'ውሃ');
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('search_result_tile_food.water')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _pumpLoaded(tester);

      final barText = tester
          .widget<Text>(find.byKey(const Key('sentence_popup_text')))
          .data;
      await tester.tap(find.byKey(const Key('sentence_popup_close')));
      await _pumpLoaded(tester);
      expect(barText, 'ውሃ እፈልጋለሁ');
      expect(
        player.playedSources.isNotEmpty || tts.spokenTexts.isNotEmpty,
        isTrue,
      );
    });

    testWidgets('4. Folder browsing in Favorites -> Folders tab preserves items and builds message on tap', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final folderId = await repo!.saveFolder(
        const CommunicationFolder(
          nameAm: 'ጠዋት',
          nameEn: 'Morning',
          iconPath: 'symbols/hello.png',
          createdAt: 1000,
        ),
      );
      await repo.addTileToFolder(folderId, 'greetings.hello');
      await repo.addTileToFolder(folderId, 'food.water');

      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          settings: const AppSettings(language: 'am', editMode: true),
        ),
      );
      await _pumpLoaded(tester);

      await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await tester.tap(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_favorites')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('favorites_tab_folders')));
      await _pumpLoaded(tester);

      // Edit mode reveals Manage Folders button
      expect(find.byKey(const Key('folders_manage_btn')), findsOneWidget);
      expect(find.byKey(Key('folder_browser_tile_$folderId')), findsOneWidget);

      // Exit edit mode via Done -> browse folder in Child Mode & select item to speak
      await tester.tap(find.byKey(const Key('edit_bar_done')));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(Key('folder_browser_tile_$folderId')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_food.water')), findsOneWidget);

      await tester.tap(find.byKey(const Key('item_tile_food.water')));
      await _pumpLoaded(tester);
      final barText = tester
          .widget<Text>(find.byKey(const Key('sentence_popup_text')))
          .data;
      await tester.tap(find.byKey(const Key('sentence_popup_close')));
      await _pumpLoaded(tester);
      expect(barText, 'ውሃ እፈልጋለሁ');
    });
  });
}
