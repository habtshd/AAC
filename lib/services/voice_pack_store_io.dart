import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

// Android / desktop: one MP3 file per clip under <appSupport>/voice_packs/<packId>/.

Directory? _root;

Future<Directory> _packDir(String packId) async {
  _root ??= Directory('${(await getApplicationSupportDirectory()).path}/voice_packs');
  final dir = Directory('${_root!.path}/$packId');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<Source?> readVoicePackSourceImpl(String packId, String filename) async {
  try {
    final file = File('${(await _packDir(packId)).path}/$filename');
    if (await file.exists() && await file.length() > 0) {
      return DeviceFileSource(file.path);
    }
  } catch (_) {}
  return null;
}

Future<Uint8List?> readVoicePackBytesImpl(
    String packId, String filename) async {
  try {
    final file = File('${(await _packDir(packId)).path}/$filename');
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

Future<bool> hasVoicePackFileImpl(String packId, String filename) async {
  try {
    final file = File('${(await _packDir(packId)).path}/$filename');
    return await file.exists() && await file.length() > 0;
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
    final dir = await _packDir(packId);
    final file = File('${dir.path}/$filename');
    final tmp = File('${file.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  } catch (_) {}
}

Future<void> deleteVoicePackImpl(String packId) async {
  try {
    final dir = await _packDir(packId);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}
