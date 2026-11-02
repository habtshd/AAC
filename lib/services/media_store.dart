import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Returns (and creates if needed) a custom_media folder inside the app documents directory.
Future<Directory> getCustomMediaDirectory() async {
  final docsDir = await getApplicationDocumentsDirectory();
  final mediaDir = Directory(p.join(docsDir.path, 'custom_media'));
  if (!await mediaDir.exists()) {
    await mediaDir.create(recursive: true);
  }
  return mediaDir;
}

/// Copies the picked image into custom_media under a unique name and returns the absolute path.
Future<String> saveImage(File picked) async {
  final mediaDir = await getCustomMediaDirectory();
  final ext =
      p.extension(picked.path).isNotEmpty ? p.extension(picked.path) : '.png';
  final uniqueName =
      'img_${DateTime.now().microsecondsSinceEpoch}_${picked.hashCode}$ext';
  final destination = File(p.join(mediaDir.path, uniqueName));
  await picked.copy(destination.path);
  return destination.path;
}

/// Returns a unique absolute path for a new recording.
Future<String> newAudioPath() async {
  final mediaDir = await getCustomMediaDirectory();
  final uniqueName = 'rec_${DateTime.now().microsecondsSinceEpoch}.m4a';
  return p.join(mediaDir.path, uniqueName);
}

/// Deletes the file at [path], ignoring any errors.
Future<void> deleteFile(String? path) async {
  if (kIsWeb || path == null || path.isEmpty) return;
  final bool isAbs = path.startsWith('/') || (path.length > 2 && path[1] == ':');
  if (!isAbs) return;
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Ignore errors per specification
  }
}

/// Namespace wrapper for convenience.
abstract final class MediaStore {
  static Future<Directory> getMediaDirectory() => getCustomMediaDirectory();
  static Future<String> saveImage(File picked) => saveImage(picked);
  static Future<String> newAudioPath() => newAudioPath();
  static Future<void> deleteFile(String? path) => deleteFile(path);
}

