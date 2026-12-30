import 'dart:math';

import 'package:dio/dio.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

const _kStorageKey = 'aac_user_id';
const _kInstallKey = 'aac_install_id';
String? _cachedUserId;
String? _cachedInstallId;

/// Random 128-bit installation ID, created once and persisted in localStorage.
String getInstallIdImpl() {
  if (_cachedInstallId != null && _cachedInstallId!.isNotEmpty) {
    return _cachedInstallId!;
  }
  try {
    final existing = web.window.localStorage.getItem(_kInstallKey)?.trim();
    if (existing != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(existing)) {
      _cachedInstallId = existing;
      return existing;
    }
    final rng = Random.secure();
    final created = List<int>.generate(16, (_) => rng.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    web.window.localStorage.setItem(_kInstallKey, created);
    _cachedInstallId = created;
    return created;
  } catch (_) {
    // Storage blocked (private mode): an in-memory ID still works for this visit.
    return _cachedInstallId ??= List<int>.generate(
            16, (_) => Random.secure().nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

void setWebUserIdImpl(String id) {
  final clean = id.trim();
  if (clean.isEmpty) return;
  try {
    web.window.localStorage.setItem(_kStorageKey, clean);
  } catch (_) {}
  _cachedUserId = clean;
}

const _kPromptKey = 'aac_account_prompt_shown';

bool wasAccountPromptShownImpl() {
  try {
    return web.window.localStorage.getItem(_kPromptKey) != null;
  } catch (_) {
    return false;
  }
}

void markAccountPromptShownImpl() {
  try {
    web.window.localStorage.setItem(_kPromptKey, '1');
  } catch (_) {}
}

void reloadAppImpl() {
  try {
    web.window.location.reload();
  } catch (_) {}
}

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
    final installId = getInstallIdImpl();
    final resp = await Dio(BaseOptions(
      // Generous on purpose: giving up early leaves the server's new ID
      // unused and a second one gets created.
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      headers: {'X-AAC-Install-Id': installId},
    )).post<dynamic>(
      '/api/user/new',
      data: <String, dynamic>{
        if (isLegacy) 'legacy_id': existing,
        'client_device_id': installId,
      },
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
