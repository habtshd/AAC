import 'dart:js_interop';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:web/web.dart' as web;

// Web: browser Cache Storage (`aac-voice-packs`) persists clips across reloads
// so downloaded PRO packs continue working offline.

const _cacheName = 'aac-voice-packs';

String _keyUrl(String packId, String filename) =>
    '${web.window.location.origin}/__voice_pack__/$packId/$filename';

Future<Source?> readVoicePackSourceImpl(String packId, String filename) async {
  final bytes = await readVoicePackBytesImpl(packId, filename);
  return bytes == null ? null : BytesSource(bytes);
}

Future<Uint8List?> readVoicePackBytesImpl(
    String packId, String filename) async {
  try {
    final cache = await web.window.caches.open(_cacheName).toDart;
    final hit = await cache.match(_keyUrl(packId, filename).toJS).toDart;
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
    final cache = await web.window.caches.open(_cacheName).toDart;
    final hit = await cache.match(_keyUrl(packId, filename).toJS).toDart;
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
  try {
    final cache = await web.window.caches.open(_cacheName).toDart;
    final response = web.Response(
      bytes.toJS,
      web.ResponseInit(
        status: 200,
        headers: web.Headers()..set('Content-Type', 'audio/mpeg'),
      ),
    );
    await cache.put(_keyUrl(packId, filename).toJS, response).toDart;
  } catch (_) {}
}

Future<void> deleteVoicePackImpl(String packId) async {
  try {
    final cache = await web.window.caches.open(_cacheName).toDart;
    final keys = (await cache.keys().toDart).toDart;
    final prefix = '/__voice_pack__/$packId/';
    for (final req in keys) {
      if (req.url.contains(prefix)) {
        await cache.delete(req).toDart;
      }
    }
  } catch (_) {}
}
