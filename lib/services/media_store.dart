import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// User-facing media validation / storage exception with clear messages.
class CustomMediaException implements Exception {
  const CustomMediaException(this.message);
  final String message;

  @override
  String toString() => message;
}

const MethodChannel _deviceMediaChannel = MethodChannel('et.aac/device');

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
  picked.copySync(destination.path);
  return destination.path;
}

bool _hasValidImageHeader(List<int> bytes) {
  final len = bytes.length;
  // PNG
  if (len >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  // JPEG
  if (len >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return true;
  }
  // GIF
  if (len >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return true;
  }
  // WebP
  if (len >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  // BMP
  if (len >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    return true;
  }
  return false;
}

/// Center-crops [sourceFile] to a square, resizes to at most [maxDimension]
/// (default 512px), re-encodes as PNG, and saves inside `custom_media/` (never `assets/`).
Future<String> processAndSaveSquareImage(
  File sourceFile, {
  int maxDimension = 512,
  int maxInputBytes = 15 * 1024 * 1024,
  Directory? targetDirOverride,
  bool simulateStorageFull = false,
}) async {
  if (simulateStorageFull) {
    throw const CustomMediaException(
      'Device storage is full. Please free up space and try again.',
    );
  }
  if (!sourceFile.existsSync()) {
    throw const CustomMediaException('Selected image file could not be found.');
  }
  final int len;
  try {
    len = sourceFile.lengthSync();
  } on FileSystemException {
    throw const CustomMediaException('Could not read the selected image file.');
  }
  if (len <= 0) {
    throw const CustomMediaException('Image file is empty or corrupt.');
  }
  if (len > maxInputBytes) {
    throw const CustomMediaException(
      'Image is too large (maximum 15 MB allowed).',
    );
  }

  ui.Image? decoded;
  ui.Image? resized;
  try {
    final bytes = sourceFile.readAsBytesSync();
    if (!_hasValidImageHeader(bytes)) {
      throw const CustomMediaException(
        'Image file is corrupt or unsupported.',
      );
    }
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    decoded = frame.image;
    codec.dispose();

    final srcW = decoded.width.toDouble();
    final srcH = decoded.height.toDouble();
    final srcSide = math.min(srcW, srcH);
    if (srcSide <= 0) {
      throw const CustomMediaException('Image dimensions are invalid.');
    }

    final cropX = (srcW - srcSide) / 2.0;
    final cropY = (srcH - srcSide) / 2.0;
    final dstSide = math.min(srcSide.toInt(), maxDimension).clamp(1, maxDimension);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      decoded,
      ui.Rect.fromLTWH(cropX, cropY, srcSide, srcSide),
      ui.Rect.fromLTWH(0, 0, dstSide.toDouble(), dstSide.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    resized = await picture.toImage(dstSide, dstSide);
    picture.dispose();

    final pngData = await resized.toByteData(format: ui.ImageByteFormat.png);
    if (pngData == null || pngData.lengthInBytes == 0) {
      throw const CustomMediaException('Could not compress the selected image.');
    }

    final mediaDir = targetDirOverride ?? await getCustomMediaDirectory();
    if (!mediaDir.existsSync()) {
      mediaDir.createSync(recursive: true);
    }
    final uniqueName = 'img_${DateTime.now().microsecondsSinceEpoch}.png';
    final destination = File(p.join(mediaDir.path, uniqueName));
    destination.writeAsBytesSync(
      pngData.buffer.asUint8List(),
      flush: true,
    );
    return destination.path;
  } on CustomMediaException {
    rethrow;
  } on FileSystemException {
    throw const CustomMediaException(
      'Device storage is full. Please free up space and try again.',
    );
  } catch (_) {
    throw const CustomMediaException(
      'Image file is corrupt or unsupported.',
    );
  } finally {
    decoded?.dispose();
    resized?.dispose();
  }
}

/// Validates recording duration/size/integrity and saves the audio file into app storage.
Future<String> validateAndSaveAudioFile(
  File sourceFile, {
  Duration? duration,
  int maxSeconds = 10,
  int maxBytes = 10 * 1024 * 1024,
  Directory? targetDirOverride,
  bool simulateStorageFull = false,
}) async {
  if (simulateStorageFull) {
    throw const CustomMediaException(
      'Device storage is full. Please free up space and try again.',
    );
  }
  if (duration != null && duration > Duration(seconds: maxSeconds)) {
    throw CustomMediaException(
      'Recording is too long (maximum $maxSeconds seconds allowed).',
    );
  }
  if (!sourceFile.existsSync()) {
    throw const CustomMediaException('Audio file could not be found.');
  }
  final int len;
  try {
    len = sourceFile.lengthSync();
  } on FileSystemException {
    throw const CustomMediaException('Could not read the audio file.');
  }
  if (len <= 0) {
    throw const CustomMediaException('Audio file is empty or corrupt.');
  }
  if (len > maxBytes) {
    throw const CustomMediaException(
      'Audio file is too large (maximum 10 MB allowed).',
    );
  }

  try {
    final mediaDir = targetDirOverride ?? await getCustomMediaDirectory();
    if (!mediaDir.existsSync()) {
      mediaDir.createSync(recursive: true);
    }
    final ext = p.extension(sourceFile.path).isNotEmpty
        ? p.extension(sourceFile.path)
        : '.m4a';
    final uniqueName = 'aud_${DateTime.now().microsecondsSinceEpoch}$ext';
    final destination = File(p.join(mediaDir.path, uniqueName));
    if (p.equals(sourceFile.path, destination.path)) {
      return destination.path;
    }
    sourceFile.copySync(destination.path);
    return destination.path;
  } on FileSystemException {
    throw const CustomMediaException(
      'Device storage is full. Please free up space and try again.',
    );
  } catch (_) {
    throw const CustomMediaException('Could not save the audio file.');
  }
}

/// Opens the native device audio file picker via MethodChannel (`et.aac/device`).
/// Returns null if cancelled or unavailable.
Future<String?> pickDeviceAudioFile() async {
  if (kIsWeb) return null;
  try {
    return await _deviceMediaChannel.invokeMethod<String>('pickAudioFile');
  } catch (_) {
    return null;
  }
}

/// Returns a unique absolute path for a new recording.
Future<String> newAudioPath({Directory? targetDirOverride}) async {
  final mediaDir = targetDirOverride ?? await getCustomMediaDirectory();
  final uniqueName = 'rec_${DateTime.now().microsecondsSinceEpoch}.m4a';
  return p.join(mediaDir.path, uniqueName);
}

/// Deletes the file at [path] in app storage, ignoring errors and never touching `assets/`.
Future<void> deleteFile(String? path) async {
  if (kIsWeb || path == null || path.isEmpty) return;
  final bool isAbs = path.startsWith('/') || (path.length > 2 && path[1] == ':');
  if (!isAbs) return;
  try {
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
  } catch (_) {
    // Ignore errors per specification
  }
}

/// Namespace wrapper delegating to top-level media helpers.
abstract final class MediaStore {
  static Future<Directory> getMediaDirectory() => getCustomMediaDirectory();
  static Future<String> saveImageFile(File picked) => _saveImage(picked);
  static Future<String> saveImage(File picked) => _saveImage(picked);
  static Future<String> processSquareImage(
    File picked, {
    int maxDimension = 512,
    int maxInputBytes = 15 * 1024 * 1024,
    Directory? targetDirOverride,
    bool simulateStorageFull = false,
  }) =>
      processAndSaveSquareImage(
        picked,
        maxDimension: maxDimension,
        maxInputBytes: maxInputBytes,
        targetDirOverride: targetDirOverride,
        simulateStorageFull: simulateStorageFull,
      );
  static Future<String> saveAudioFile(
    File picked, {
    Duration? duration,
    int maxSeconds = 10,
    int maxBytes = 10 * 1024 * 1024,
    Directory? targetDirOverride,
    bool simulateStorageFull = false,
  }) =>
      validateAndSaveAudioFile(
        picked,
        duration: duration,
        maxSeconds: maxSeconds,
        maxBytes: maxBytes,
        targetDirOverride: targetDirOverride,
        simulateStorageFull: simulateStorageFull,
      );
  static Future<String> newAudioPath() => _newAudioPath();
  static Future<void> deleteFile(String? path) => _deleteFile(path);
}

Future<String> _saveImage(File picked) => saveImage(picked);
Future<String> _newAudioPath() => newAudioPath();
Future<void> _deleteFile(String? path) => deleteFile(path);
