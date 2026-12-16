import 'dart:math';

import 'package:web/web.dart' as web;

const _kStorageKey = 'aac_user_id';
String? _cachedUserId;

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
