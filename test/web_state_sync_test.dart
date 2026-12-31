import 'dart:convert';

import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/services/web_state_sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// A server that can be offline, or refuse one change.
class _Server {
  final List<Map<String, dynamic>> saved = [];
  Map<String, dynamic> settings = {};
  int offlineFor = 0;
  String? refuse;
  int fetches = 0;
  void Function()? duringFetch;
  void Function()? duringSend;

  void _online() {
    if (offlineFor > 0) {
      offlineFor--;
      throw Exception('offline');
    }
  }

  Future<Map<String, dynamic>> fetch() async {
    _online();
    fetches++;
    final state = {'settings': Map<String, dynamic>.from(settings)};
    duringFetch?.call();
    duringFetch = null;
    return state;
  }

  Future<void> send(List<Map<String, dynamic>> ops) async {
    _online();
    duringSend?.call();
    duringSend = null;
    for (var i = 0; i < ops.length; i++) {
      if (ops[i]['id'] == refuse && refuse != null) throw SyncOpRefused(i);
      saved.add(ops[i]);
      if (ops[i]['type'] == 'upsert_setting') {
        settings['${ops[i]['key']}'] = ops[i]['value'];
      }
    }
  }
}

void main() {
  late _Server server;
  String? stored;
  late List<Map<String, dynamic>> shown;

  WebStateSync make() {
    final s = WebStateSync(
      fetchState: server.fetch,
      sendOps: server.send,
      applyState: (state) async => shown.add(state),
      readPending: () async => stored,
      writePending: (d) async => stored = d,
      debounce: const Duration(milliseconds: 1),
      retryBase: const Duration(milliseconds: 1),
      retryMax: const Duration(milliseconds: 3),
    );
    addTearDown(s.stop);
    return s;
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(done(), isTrue);
  }

  Map<String, dynamic> op(int n) => {'type': 'x', 'id': '$n'};

  setUp(() {
    server = _Server();
    stored = null;
    shown = [];
  });

  test('loads again after the server was unreachable', () async {
    server.offlineFor = 3;
    final sync = make();
    await sync.start();
    expect(sync.loaded, isFalse);
    await until(() => sync.loaded);
    expect(shown, hasLength(1));
  });

  test('changes are sent in order after an outage, and kept meanwhile',
      () async {
    final sync = make();
    await sync.start();
    server.offlineFor = 4;
    for (var i = 0; i < 45; i++) {
      sync.add(op(i));
    }
    expect(jsonDecode(stored!) as List, hasLength(45));
    await until(() => sync.pendingCount == 0);
    expect(server.saved.map((e) => e['id']), [for (var i = 0; i < 45; i++) '$i']);
    expect(stored, isNull);
  });

  test('changes left from a closed page are saved before loading', () async {
    stored = jsonEncode([op(1), op(2)]);
    final sync = make();
    await sync.start();
    expect(server.saved, hasLength(2));
    expect(sync.loaded, isTrue);
    expect(server.fetches, 2);
    expect(stored, isNull);
  });

  test('a tile changed while loading does not erase the others', () async {
    server.settings['tiles'] = jsonEncode({'a': 1, 'b': 1});
    final sync = make();
    server.duringFetch = () => sync.add(
        {'type': 'upsert_setting', 'key': 'tiles', 'value': '{"b":2}'});
    server.duringSend = () => sync.add(
        {'type': 'upsert_setting', 'key': 'tiles', 'value': '{"b":2,"c":3}'});
    await sync.start();
    await until(() => sync.loaded && sync.pendingCount == 0);
    expect(jsonDecode('${server.settings['tiles']}'), {'a': 1, 'b': 2, 'c': 3});
  });

  test('one change that is always refused does not block the rest', () async {
    server.refuse = '1';
    final sync = make();
    await sync.start();
    sync
      ..add(op(0))
      ..add(op(1))
      ..add(op(2));
    await until(() => sync.pendingCount == 0);
    expect(server.saved.map((e) => e['id']), ['0', '2']);
  });

  group('web repository', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('showing the server state sends nothing back, and new IDs are free',
        () async {
      final a = await InMemoryRepository.loadFromSeed();
      final folder = await a.saveFolder(const CommunicationFolder(
          id: 0, nameAm: 'ቤት', color: 0xFF000000, sortOrder: 0, createdAt: 1));
      await a.addTileToFolder(folder, 'food.water');
      final backup = await a.exportBackup();

      final b = await InMemoryRepository.loadFromSeed();
      final ops = <Map<String, dynamic>>[];
      b.onSyncOp = ops.add;
      b.applyServerState(jsonDecode(jsonEncode(backup)) as Map<String, dynamic>);
      expect(ops, isEmpty);
      expect((await b.getFolders()).single.id, folder);
      final next = await b.saveFolder(const CommunicationFolder(
          id: 0, nameAm: 'ሌላ', color: 0xFF000000, sortOrder: 1, createdAt: 2));
      expect(next, isNot(folder));
      expect(next, lessThan(1 << 31));
      expect(await b.getFolders(), hasLength(2));
    });

    test('restoring twice makes no copies and leaves the PIN and plan alone',
        () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final folder = await repo.saveFolder(const CommunicationFolder(
          id: 0, nameAm: 'ቤት', color: 0xFF000000, sortOrder: 0, createdAt: 1));
      await repo.addTileToFolder(folder, 'food.water');
      final backup = jsonDecode(jsonEncode(await repo.exportBackup()))
          as Map<String, dynamic>;
      (backup['settings'] as Map)
        ..['edit_pin'] = '0000'
        ..['sub_status'] = 'pro';
      await repo.saveSetting('edit_pin', '1234');
      await repo.importBackup(backup);
      await repo.importBackup(backup);
      expect(await repo.getFolders(), hasLength(1));
      expect(await repo.getSetting('edit_pin'), '1234');
      expect(await repo.getSetting('sub_status'), isNot('pro'));
    });

    test('reset clears the server copy too and keeps the PIN', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      await repo.saveSetting('edit_pin', '1234');
      await repo.toggleFavoriteKey('food.water');
      final ops = <Map<String, dynamic>>[];
      repo.onSyncOp = ops.add;
      await repo.resetAllData();
      expect(ops.map((e) => e['type']), contains('reset_all'));
      expect(await repo.getFavoriteKeys(), isEmpty);
      expect(await repo.getSetting('edit_pin'), '1234');
    });
  });
}
