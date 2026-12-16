import 'dart:math';

import 'package:dio/dio.dart';
import 'package:web/web.dart' as web;

const _kStorageKey = 'aac_user_id';
String? _cachedUserId;

/// Fetches a sequential ID from the server for browsers that don't have one.
/// Existing stored IDs are left untouched. If the server is unreachable, the
/// browser keeps its random local ID so the app still works offline.
Future<void> ensureWebUserIdImpl() async {
  try {
    final existing = web.window.localStorage.getItem(_kStorageKey);
    if (existing != null && existing.trim().isNotEmpty) return;
    final resp = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 3),
      receiveTimeout: const Duration(seconds: 3),
    )).post<dynamic>('/api/user/new');
    final data = resp.data;
    final id = data is Map ? data['id'] : null;
    if (id is String && id.trim().isNotEmpty) {
      web.window.localStorage.setItem(_kStorageKey, id.trim());
      _cachedUserId = id.trim();
    }
  } catch (_) {
    // Offline or server error: getWebUserIdImpl() will create a local ID.
  }
}

String getWebUserIdImpl() {
  if (_cachedUserId != null && _cachedUserId!.isNotEmpty) {
    return _cachedUserId!;
  }
  try {
    final existing = web.window.localStorage.getItem(_kStorageKey);
    if (existing != null && existing.trim().isNotEmpty) {
      _cachedUserId = existing.trim();
      return _cachedUserId!;
    }
    final rng = Random();
    final suffix = List<int>.generate(12, (_) => rng.nextInt(16))
        .map((n) => n.toRadixString(16))
        .join();
    final generated = 'u_${DateTime.now().millisecondsSinceEpoch}_$suffix';
    web.window.localStorage.setItem(_kStorageKey, generated);
    _cachedUserId = generated;
    return generated;
  } catch (_) {
    return 'web_anon';
  }
}
