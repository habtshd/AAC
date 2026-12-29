import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

import 'voice_pack_store.dart' show kVoicePackCompleteMarker;

// Android / desktop: one MP3 file per clip under <appSupport>/voice_packs/<packId>/.

Directory? _root;

/// Packs whose folder was already created by this run, so saving ~1250 clips
/// does not check the folder every time.
final Map<String, Future<void>> _createdDirs = {};

int _tmpCounter = 0;

/// Folder of [packId]; it may not exist yet.
Future<Directory> _packDir(String packId) async {
  _root ??= Directory(
      '${(await getApplicationSupportDirectory()).path}/voice_packs');
  return Directory('${_root!.path}/$packId');
}

Future<void> _ensureDir(String packId, Directory dir) async {
  try {
    await (_createdDirs[packId] ??= dir.create(recursive: true));
  } catch (_) {
    _createdDirs.remove(packId);
    rethrow;
  }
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
  final dir = await _packDir(packId);
  for (var attempt = 1;; attempt++) {
    try {
      await _ensureDir(packId, dir);
      await _writeAtomically(dir, filename, bytes);
      return;
    } on FileSystemException {
      if (attempt == 4) rethrow;
      // The folder may have been deleted, or (on Windows) the clip may be
      // open or being replaced by another writer for a moment.
      _createdDirs.remove(packId);
      await Future<void>.delayed(Duration(milliseconds: 20 * attempt));
    }
  }
}

Future<void> _writeAtomically(
    Directory dir, String filename, Uint8List bytes) async {
  // Unique per write, so two writers of one clip never share a file. The
  // counter restarts with the app, so files left by a crash get reused.
  final tmp = File('${dir.path}/${_tmpCounter++}.part');
  try {
    // Clips are verified by hash, so only the marker needs a slow flush.
    await tmp.writeAsBytes(bytes, flush: filename == kVoicePackCompleteMarker);
    await tmp.rename('${dir.path}/$filename');
  } catch (_) {
    try {
      await tmp.delete();
    } catch (_) {}
    rethrow;
  }
}

Future<void> deleteVoicePackImpl(String packId) async {
  _createdDirs.remove(packId);
  try {
    final dir = await _packDir(packId);
    // Marker first: a half-finished delete must not look like a full pack.
    final marker = File('${dir.path}/$kVoicePackCompleteMarker');
    if (await marker.exists()) await marker.delete();
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {
  } finally {
    // A save running at the same time may have cached the folder again.
    _createdDirs.remove(packId);
  }
}
