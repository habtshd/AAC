import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

// Android / desktop: one MP3 file per clip in the app's support folder.

Directory? _dir;

Future<Directory> _folder() async {
  if (_dir != null) return _dir!;
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/male_voice');
  await dir.create(recursive: true);
  return _dir = dir;
}

String _name(String key) => '${sha256.convert(utf8.encode(key))}.mp3';

Future<Uint8List?> readStoredMaleVoiceImpl(String key) async {
  try {
    final file = File('${(await _folder()).path}/${_name(key)}');
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

Future<void> storeMaleVoiceImpl(String key, Uint8List bytes) async {
  try {
    final dir = await _folder();
    final file = File('${dir.path}/${_name(key)}');
    // Write to a temp file first so an interrupted write never leaves a broken clip.
    final tmp = File('${file.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  } catch (_) {}
}
