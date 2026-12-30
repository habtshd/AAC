import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

// Web: the browser's Cache Storage, which keeps binary clips across reloads.

const _cacheName = 'aac-male-voice';

String _url(String key) =>
    '${web.window.location.origin}/__male_voice__/${sha256.convert(utf8.encode(key))}.mp3';

Future<Uint8List?> readStoredMaleVoiceImpl(String key) async {
  try {
    final cache = await web.window.caches.open(_cacheName).toDart;
    final hit = await cache.match(_url(key).toJS).toDart;
    if (hit == null) return null;
    final buffer = await hit.arrayBuffer().toDart;
    final bytes = buffer.toDart.asUint8List();
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

Future<void> storeMaleVoiceImpl(String key, Uint8List bytes) async {
  try {
    final cache = await web.window.caches.open(_cacheName).toDart;
    final response = web.Response(
      bytes.toJS,
      web.ResponseInit(
        status: 200,
        headers: web.Headers()..set('Content-Type', 'audio/mpeg'),
      ),
    );
    await cache.put(_url(key).toJS, response).toDart;
  } catch (_) {}
}
