import 'dart:async';
import 'dart:convert';

/// The server saved only the first [applied] of the changes sent to it, and
/// refused the one after them.
class SyncOpRefused implements Exception {
  const SyncOpRefused(this.applied);
  final int applied;
}

/// Keeps the web app's tiles and the server's copy the same.
///
/// Every change is kept (also in the browser's storage) until the server has
/// confirmed it, and is sent in the order it was made. Nothing the server has
/// is shown over a change that was not sent yet.
class WebStateSync {
  WebStateSync({
    required this.fetchState,
    required this.sendOps,
    required this.applyState,
    required this.readPending,
    required this.writePending,
    this.debounce = const Duration(milliseconds: 150),
    this.retryBase = const Duration(seconds: 2),
    this.retryMax = const Duration(minutes: 5),
  });

  /// The state saved on the server. Throws when it cannot be reached.
  final Future<Map<String, dynamic>> Function() fetchState;

  /// Sends changes. Throws [SyncOpRefused] when only a part was saved.
  final Future<void> Function(List<Map<String, dynamic>> ops) sendOps;
  final Future<void> Function(Map<String, dynamic> state) applyState;
  final Future<String?> Function() readPending;
  final Future<void> Function(String? data) writePending;
  final Duration debounce;
  final Duration retryBase;
  final Duration retryMax;

  static const int batchSize = 20;

  /// A change refused this often will never be accepted. Until then the
  /// waiting times add up to minutes, so a short outage loses nothing.
  static const int maxTries = 10;

  /// Marks a change made before the server's state was shown.
  static const String _early = 'made_before_load';

  final List<Map<String, dynamic>> _pending = [];
  Timer? _timer;
  bool _running = false;
  bool _loaded = false;
  bool _stopped = false;
  int _failures = 0;
  int _refusals = 0;

  bool get loaded => _loaded;
  int get pendingCount => _pending.length;

  Future<void> start() async {
    try {
      final saved = await readPending();
      if (saved != null) {
        _pending.insertAll(0, [
          for (final op in jsonDecode(saved) as List)
            if (op is Map) Map<String, dynamic>.from(op),
        ]);
      }
    } catch (_) {}
    await _run();
  }

  void add(Map<String, dynamic> op) {
    _pending.add(_loaded ? op : {...op, _early: true});
    unawaited(_save());
    // While waiting after a failure, the retry sends it.
    if (_failures == 0) _schedule(debounce);
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
  }

  void _schedule(Duration wait) {
    if (_stopped) return;
    _timer?.cancel();
    _timer = Timer(wait, _run);
  }

  Future<void> _save() async {
    try {
      await writePending(_pending.isEmpty ? null : jsonEncode(_pending));
    } catch (_) {
      // Storage full or blocked: still sent while the page stays open.
    }
  }

  Future<void> _run() async {
    if (_running || _stopped) return;
    _running = true;
    try {
      if (_loaded) {
        await _flush();
      } else {
        await _load();
      }
      _failures = 0;
    } catch (_) {
      _failures++;
    } finally {
      _running = false;
    }
    if (_failures > 0) {
      final shift = _failures > 12 ? 12 : _failures - 1;
      final wait = retryBase * (1 << shift);
      _schedule(wait > retryMax ? retryMax : wait);
    } else if (_pending.isNotEmpty) {
      _schedule(debounce);
    }
  }

  Future<void> _load() async {
    while (true) {
      final state = await fetchState();
      if (_pending.isEmpty) {
        await applyState(state);
        _loaded = true;
        return;
      }
      // Changes were made before this state arrived: save them first, then
      // fetch again so they are part of what is shown.
      _mergeEarlySettings(state);
      await _flush(_pending.length);
    }
  }

  /// Settings such as the changed tiles are saved as one block. A block made
  /// before loading holds only the new change, so what the server already has
  /// is added to it.
  void _mergeEarlySettings(Map<String, dynamic> state) {
    final settings = state['settings'];
    for (var i = 0; i < _pending.length; i++) {
      final op = _pending[i];
      if (op[_early] != true) continue;
      final next = Map<String, dynamic>.from(op)..remove(_early);
      if (op['type'] == 'upsert_setting' && settings is Map) {
        final mine = _asMap(op['value']);
        final theirs = _asMap(settings[op['key']]);
        if (mine != null && theirs != null) {
          next['value'] = jsonEncode({...theirs, ...mine});
        }
      }
      _pending[i] = next;
    }
  }

  static Map<String, dynamic>? _asMap(Object? raw) {
    if (raw is! String || !raw.trimLeft().startsWith('{')) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Sends the first [count] changes, or all of them.
  Future<void> _flush([int? count]) async {
    var left = count;
    while (_pending.isNotEmpty && (left == null || left > 0)) {
      final size = left == null || left > batchSize ? batchSize : left;
      final batch = _pending.take(size).toList();
      final before = _pending.length;
      try {
        await sendOps(batch);
        _pending.removeRange(0, batch.length);
        if (left != null) left -= batch.length;
        _refusals = 0;
      } on SyncOpRefused catch (e) {
        final applied = e.applied.clamp(0, batch.length - 1);
        if (applied > 0) {
          _pending.removeRange(0, applied);
          _refusals = 0;
        }
        if (++_refusals < maxTries) {
          await _save();
          rethrow;
        }
        _pending.removeAt(0);
        if (left != null) left -= before - _pending.length;
        _refusals = 0;
      }
      await _save();
    }
  }
}
