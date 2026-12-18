import 'dart:math';

import 'package:dio/dio.dart';
import 'package:web/web.dart' as web;

const _kStorageKey = 'aac_user_id';
String? _cachedUserId;

/// Makes sure this browser has a sequential ID (UA0001...).
///
/// - No stored ID: asks the server for a new one.
/// - Old random ID (`u_...`): sends it as `legacy_id`; the server returns the
///   UA number its data was moved to, and the browser switches to it.
/// - Anything else (already UA): left untouched.
///
/// If the server is unreachable, the browser keeps its current ID (the server
/// still translates old IDs on every request), so the app works offline.
Future<void> ensureWebUserIdImpl() async {
  try {
    final existing = web.window.localStorage.getItem(_kStorageKey)?.trim();
    final isLegacy = existing != null && existing.startsWith('u_');
    if (existing != null && existing.isNotEmpty && !isLegacy) return;
    final resp = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 3),
      receiveTimeout: const Duration(seconds: 3),
    )).post<dynamic>(
      '/api/user/new',
      data: isLegacy ? <String, dynamic>{'legacy_id': existing} : null,
    );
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

void adoptDeviceUserIdImpl(String id) {
  try {
    web.window.localStorage.setItem(_kStorageKey, id);
  } catch (_) {}
  _cachedUserId = id;
}

void forgetDeviceUserIdImpl() {
  try {
    web.window.localStorage.removeItem(_kStorageKey);
  } catch (_) {}
  _cachedUserId = null;
}
