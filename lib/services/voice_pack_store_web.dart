import 'dart:js_interop';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

import 'voice_pack_store.dart' show kVoicePackCompleteMarker;

// Web: browser Cache Storage (`aac-voice-packs`) persists clips across reloads
// so downloaded PRO packs continue working offline.

const _cacheName = 'aac-voice-packs';

Future<web.Cache>? _cache;

/// Runs [action] on the cache, which is opened once and reused. If opening or
/// [action] fails, the cache is opened again and [action] retried once.
Future<T> _withCache<T>(Future<T> Function(web.Cache cache) action) async {
  for (var retried = false;; retried = true) {
    final opened = _cache ??= _openCache();
    try {
      return await action(await opened);
    } catch (_) {
      if (identical(_cache, opened)) _cache = null;
      if (retried) rethrow;
    }
  }
}

Future<web.Cache> _openCache() async =>
    await web.window.caches.open(_cacheName).toDart;

String _keyUrl(String packId, String filename) =>
    '${web.window.location.origin}/__voice_pack__/$packId/$filename';

Future<Source?> readVoicePackSourceImpl(String packId, String filename) async {
  final bytes = await readVoicePackBytesImpl(packId, filename);
  return bytes == null ? null : BytesSource(bytes);
}

Future<Uint8List?> readVoicePackBytesImpl(
    String packId, String filename) async {
  try {
    final key = _keyUrl(packId, filename).toJS;
    final hit = await _withCache((cache) => cache.match(key).toDart);
    if (hit == null) return null;
    final buffer = await hit.arrayBuffer().toDart;
    final bytes = buffer.toDart.asUint8List();
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

Future<bool> hasVoicePackFileImpl(String packId, String filename) async {
  try {
    final key = _keyUrl(packId, filename).toJS;
    final hit = await _withCache((cache) => cache.match(key).toDart);
    return hit != null;
  } catch (_) {
    return false;
  }
}

Future<void> storeVoicePackFileImpl(
  String packId,
  String filename,
  Uint8List bytes,
) async {
  // Errors (e.g. storage full) are dropped; callers read the clip back.
  try {
    final key = _keyUrl(packId, filename).toJS;
    await _withCache((cache) {
      // Built per attempt: a response body can only be used once.
      final response = web.Response(
        bytes.toJS,
        web.ResponseInit(
          status: 200,
          headers: web.Headers()..set('Content-Type', 'audio/mpeg'),
        ),
      );
      return cache.put(key, response).toDart;
    });
  } catch (_) {}
}

Future<void> deleteVoicePackImpl(String packId) async {
  try {
    final prefix = '/__voice_pack__/$packId/';
    final marker = _keyUrl(packId, kVoicePackCompleteMarker).toJS;
    await _withCache((cache) async {
      // Marker first: a half-finished delete must not look like a full pack.
      await cache.delete(marker).toDart;
      final keys = (await cache.keys().toDart).toDart;
      await Future.wait([
        for (final req in keys)
          if (req.url.contains(prefix)) cache.delete(req).toDart,
      ]);
    });
  } catch (_) {}
}
