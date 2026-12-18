import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'web_media_picker.dart';
import 'web_user_identity.dart';

/// Returns true when [path] is an in-memory `data:` URI or browser `blob:` URI.
bool isInlineOrBlobMedia(String? path) =>
    path != null && (path.startsWith('data:') || path.startsWith('blob:'));

/// Returns true when [path] points to Neon Object Storage (`/api/media/...`) or an HTTP(S) URL.
bool isRemoteMediaUrl(String? path) =>
    path != null &&
    (path.startsWith('/api/media/') ||
        path.startsWith('https://') ||
        path.startsWith('http://'));

/// Uploads raw media [bytes] to the Web Worker `/api/media?folder=<folder>`
/// backed by Neon Object Storage, returning `/api/media/<object_key>` on success.
Future<String?> uploadWebMediaBytes(
  Uint8List bytes, {
  required String mimeType,
  String folder = 'images',
}) async {
  if (!kIsWeb || bytes.isEmpty) return null;
  try {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 20),
        // Lets the server file the upload under the device (and its account).
        headers: webIdentityHeaders(),
      ),
    );
    final resp = await dio.post<dynamic>(
      '/api/media?folder=$folder',
      data: bytes,
      options: Options(
        contentType: mimeType,
        responseType: ResponseType.json,
      ),
    );
    final data = resp.data;
    if (resp.statusCode == 200 && data is Map && data['url'] is String) {
      return data['url'] as String;
    }
  } catch (_) {}
  return null;
}

/// On Web, uploads an inline `data:audio/...` or `blob:...` recording/upload to
/// Neon Object Storage so it persists permanently across sessions.
Future<String> persistWebAudioUrl(String path) async {
  if (!kIsWeb || path.isEmpty || isRemoteMediaUrl(path)) return path;
  try {
    if (path.startsWith('data:audio/')) {
      final commaIdx = path.indexOf(',');
      if (commaIdx != -1 && commaIdx + 1 < path.length) {
        final header = path.substring(5, commaIdx);
        final mime = header.split(';').first.trim();
        final bytes = base64Decode(path.substring(commaIdx + 1));
        final uploaded = await uploadWebMediaBytes(
          bytes,
          mimeType: mime.isEmpty ? 'audio/mpeg' : mime,
          folder: 'audio',
        );
        if (uploaded != null) return uploaded;
      }
    } else if (path.startsWith('blob:')) {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final resp = await dio.get<List<int>>(
        path,
        options: Options(responseType: ResponseType.bytes),
      );
      final raw = resp.data;
      if (raw != null && raw.isNotEmpty) {
        final ct = (resp.headers.value('content-type') ?? 'audio/webm')
            .split(';')
            .first
            .trim();
        final uploaded = await uploadWebMediaBytes(
          Uint8List.fromList(raw),
          mimeType: ct.isEmpty ? 'audio/webm' : ct,
          folder: 'audio',
        );
        if (uploaded != null) return uploaded;
      }
    }
  } catch (_) {}
  return path;
}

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

String? _detectImageMimeType(List<int> bytes) {
  final len = bytes.length;
  // PNG
  if (len >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  // JPEG
  if (len >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  // GIF
  if (len >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return 'image/gif';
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
    return 'image/webp';
  }
  // BMP
  if (len >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    return 'image/bmp';
  }
  return null;
}

/// Center-crops raw image [bytes] to a square, resizes to at most [maxDimension]
/// (default 512px), re-encodes as PNG, and saves to app storage (or returns a
/// `data:image/...;base64,...` URI on Web).
Future<String> processAndSaveSquareImageBytes(
  Uint8List bytes, {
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
  if (bytes.isEmpty) {
    throw const CustomMediaException('Image file is empty or corrupt.');
  }
  if (bytes.length > maxInputBytes) {
    throw const CustomMediaException(
      'Image is too large (maximum 15 MB allowed).',
    );
  }
  final mime = _detectImageMimeType(bytes);
  if (mime == null) {
    throw const CustomMediaException(
      'Image file is corrupt or unsupported.',
    );
  }

  ui.Image? decoded;
  ui.Image? resized;
  try {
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
      if (kIsWeb && targetDirOverride == null) {
        return 'data:$mime;base64,${base64Encode(bytes)}';
      }
      throw const CustomMediaException('Could not compress the selected image.');
    }
    final pngBytes = pngData.buffer.asUint8List();

    if (kIsWeb && targetDirOverride == null) {
      final uploaded = await uploadWebMediaBytes(
        pngBytes,
        mimeType: 'image/png',
        folder: 'images',
      );
      return uploaded ?? 'data:image/png;base64,${base64Encode(pngBytes)}';
    }

    try {
      final mediaDir = targetDirOverride ?? await getCustomMediaDirectory();
      if (!mediaDir.existsSync()) {
        mediaDir.createSync(recursive: true);
      }
      final uniqueName = 'img_${DateTime.now().microsecondsSinceEpoch}.png';
      final destination = File(p.join(mediaDir.path, uniqueName));
      destination.writeAsBytesSync(pngBytes, flush: true);
      return destination.path;
    } on MissingPluginException {
      return 'data:image/png;base64,${base64Encode(pngBytes)}';
    }
  } on CustomMediaException {
    rethrow;
  } on FileSystemException {
    throw const CustomMediaException(
      'Device storage is full. Please free up space and try again.',
    );
  } catch (_) {
    if (kIsWeb && targetDirOverride == null) {
      return 'data:$mime;base64,${base64Encode(bytes)}';
    }
    throw const CustomMediaException(
      'Image file is corrupt or unsupported.',
    );
  } finally {
    decoded?.dispose();
    resized?.dispose();
  }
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

  final Uint8List bytes;
  try {
    bytes = sourceFile.readAsBytesSync();
  } on FileSystemException {
    throw const CustomMediaException('Could not read the selected image file.');
  }
  return processAndSaveSquareImageBytes(
    bytes,
    maxDimension: maxDimension,
    maxInputBytes: maxInputBytes,
    targetDirOverride: targetDirOverride,
    simulateStorageFull: simulateStorageFull,
  );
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

/// Opens an audio file picker across Web, Windows Desktop, and Android.
/// Returns a file path or `data:audio/...;base64,...` URI, or `null` if cancelled.
Future<String?> pickDeviceAudioFile() async {
  if (kIsWeb) {
    final result = await pickWebAudioDataUrl();
    if (result.error != null) {
      throw CustomMediaException(result.error!);
    }
    final rawUrl = result.dataUrl;
    if (rawUrl == null) return null;
    return persistWebAudioUrl(rawUrl);
  }
  if (Platform.isWindows) {
    try {
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-STA',
        '-Command',
        "Add-Type -AssemblyName System.Windows.Forms; "
            r"$d = New-Object System.Windows.Forms.OpenFileDialog; "
            r"$d.Filter = 'Audio Files|*.mp3;*.wav;*.m4a;*.aac;*.ogg;*.flac;*.webm'; "
            r"if ($d.ShowDialog() -eq 'OK') { [Console]::Out.Write($d.FileName) }",
      ]);
      final path = res.stdout.toString().trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }
  try {
    return await _deviceMediaChannel.invokeMethod<String>('pickAudioFile');
  } catch (_) {
    return null;
  }
}

/// Returns a unique absolute path for a new recording.
Future<String> newAudioPath({
  Directory? targetDirOverride,
  String ext = '.m4a',
}) async {
  final mediaDir = targetDirOverride ?? await getCustomMediaDirectory();
  final cleanExt = ext.startsWith('.') ? ext : '.$ext';
  final uniqueName = 'rec_${DateTime.now().microsecondsSinceEpoch}$cleanExt';
  return p.join(mediaDir.path, uniqueName);
}

/// Deletes the file at [path] in app storage, ignoring errors and never touching `assets/`.
Future<void> deleteFile(String? path) async {
  if (kIsWeb ||
      path == null ||
      path.isEmpty ||
      isInlineOrBlobMedia(path) ||
      isRemoteMediaUrl(path)) {
    return;
  }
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
