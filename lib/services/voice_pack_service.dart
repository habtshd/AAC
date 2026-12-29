import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../app_config.dart';
import 'voice_pack_store.dart';
import 'web_user_identity.dart';

/// Metadata for one downloadable PRO voice pack.
class VoicePackInfo {
  const VoicePackInfo({
    required this.id,
    required this.lang,
    required this.gender,
    required this.label,
    required this.version,
    required this.fileCount,
    required this.totalBytes,
  });

  factory VoicePackInfo.fromJson(Map<String, dynamic> json) => VoicePackInfo(
        id: (json['id'] ?? '').toString(),
        lang: (json['lang'] ?? '').toString(),
        gender: (json['gender'] ?? '').toString(),
        label: (json['label'] ?? '').toString(),
        version: (json['version'] ?? '1').toString(),
        fileCount: (json['fileCount'] as num?)?.toInt() ?? 0,
        totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String lang;
  final String gender;
  final String label;
  final String version;
  final int fileCount;
  final int totalBytes;

  double get sizeMb => totalBytes / 1000000.0;
}

/// Progress snapshot emitted during [VoicePackService.downloadPack].
class VoicePackProgress {
  const VoicePackProgress({
    required this.completedFiles,
    required this.totalFiles,
    required this.downloadedBytes,
    required this.totalBytes,
    this.currentFile,
    this.skipped = false,
  });

  final int completedFiles;
  final int totalFiles;
  final int downloadedBytes;
  final int totalBytes;

  /// Filename that was just downloaded or verified from offline storage.
  final String? currentFile;

  /// True when the clip was already stored locally and did not need downloading.
  final bool skipped;

  double get fraction => totalFiles == 0 ? 0.0 : completedFiles / totalFiles;
}

/// Downloads and verifies PRO voice packs from the Worker API for offline use
/// on both APK/desktop (filesystem) and Web (Cache Storage).
class VoicePackService {
  VoicePackService({
    String? baseUrl,
    Dio? dio,
    Future<String?> Function()? authTokenProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? aacWorkerBase(),
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 60),
              ),
            ),
        _authTokenProvider = authTokenProvider;

  final Dio _dio;
  final Future<String?> Function()? _authTokenProvider;

  Future<Options> _authOptions({ResponseType? responseType}) async {
    final token = await _authTokenProvider?.call();
    return Options(
      responseType: responseType,
      headers: token != null && token.isNotEmpty
          ? {...webIdentityHeaders(), 'Authorization': 'Bearer $token'}
          : null,
    );
  }

  /// Fetches the public catalog of available PRO voice packs and their sizes.
  Future<List<VoicePackInfo>> fetchCatalog() async {
    final resp = await _dio.get<dynamic>(
      '/api/voice-packs',
      options: Options(responseType: ResponseType.plain),
    );
    final raw = resp.data;
    final map = raw is Map<String, dynamic>
        ? raw
        : jsonDecode(raw.toString()) as Map<String, dynamic>;
    final list = map['packs'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((e) => VoicePackInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Downloaded packs whose sounds were changed on the server since. Throws
  /// when the server cannot be reached.
  Future<Set<String>> packsWithUpdates() async {
    final saved = <String, String>{};
    for (final id in kVoicePackIds) {
      final version = await downloadedVoicePackVersion(id);
      if (version != null) saved[id] = version;
    }
    if (saved.isEmpty) return const {};
    return {
      for (final pack in await fetchCatalog())
        if (saved.containsKey(pack.id) && saved[pack.id] != pack.version)
          pack.id,
    };
  }

  static Future<bool> _isStored(
      String packId, String name, String expectedSha) async {
    if (expectedSha.isEmpty) return hasVoicePackFile(packId, name);
    final bytes = await readVoicePackBytes(packId, name);
    return bytes != null && sha256.convert(bytes).toString() == expectedSha;
  }

  static bool _isRetryableDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        return code == 429 || code == 500 || code == 502 || code == 503 || code == 504;
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
        return false;
      default:
        return true;
    }
  }

  Future<Response<T>> _getWithRetry<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    int maxAttempts = 3,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      if (cancelToken?.isCancelled == true) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: path),
          reason: 'cancelled',
        );
      }
      try {
        return await _dio.get<T>(
          path,
          queryParameters: queryParameters,
          options: options,
          cancelToken: cancelToken,
        );
      } on DioException catch (e) {
        lastError = e;
        if (attempt >= maxAttempts || !_isRetryableDioError(e)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
    }
    throw lastError!;
  }

  /// Downloads every missing/changed MP3 in [packId] for offline playback.
  ///
  /// Requires an active PRO (or admin) Bearer token from [_authTokenProvider].
  /// Skips files already stored with the same content, 
  /// interrupted downloads resume and updates only fetch the changed clips.
  Future<void> downloadPack(
    String packId, {
    void Function(VoicePackProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final manifestResp = await _getWithRetry<dynamic>(
      '/api/voice-packs/$packId/manifest',
      options: await _authOptions(responseType: ResponseType.plain),
      cancelToken: cancelToken,
    );
    final raw = manifestResp.data;
    final manifest = raw is Map<String, dynamic>
        ? raw
        : jsonDecode(raw.toString()) as Map<String, dynamic>;
    final files = (manifest['files'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final totalBytes = (manifest['totalBytes'] as num?)?.toInt() ?? 0;

    int completed = 0;
    int downloadedBytes = 0;
    for (final entry in files) {
      if (cancelToken?.isCancelled == true) break;
      final name = (entry['name'] ?? '').toString();
      final size = (entry['size'] as num?)?.toInt() ?? 0;
      final expectedSha = (entry['sha256'] ?? '').toString();
      if (name.isEmpty) continue;

      if (await _isStored(packId, name, expectedSha)) {
        completed++;
        downloadedBytes += size;
        onProgress?.call(VoicePackProgress(
          completedFiles: completed,
          totalFiles: files.length,
          downloadedBytes: downloadedBytes,
          totalBytes: totalBytes,
          currentFile: name,
          skipped: true,
        ));
        continue;
      }

      Uint8List bytes = Uint8List(0);
      for (var attempt = 1; attempt <= 3; attempt++) {
        final resp = await _getWithRetry<List<int>>(
          '/api/voice-packs/$packId/file/$name',
          // Clips are cached for a year: the hash gets past an older recording.
          queryParameters: expectedSha.isEmpty ? null : {'v': expectedSha},
          options: await _authOptions(responseType: ResponseType.bytes),
          cancelToken: cancelToken,
        );
        bytes = Uint8List.fromList(resp.data ?? const []);
        if (bytes.isEmpty) {
          if (attempt == 3) {
            throw StateError('Empty audio received for $packId/$name');
          }
          await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
          continue;
        }
        if (expectedSha.isNotEmpty) {
          final actualSha = sha256.convert(bytes).toString();
          if (actualSha != expectedSha) {
            if (attempt == 3) {
              throw StateError('Checksum mismatch for $packId/$name');
            }
            await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
            continue;
          }
        }
        break;
      }
      await storeVoicePackFile(packId, name, bytes);
      if (!await _isStored(packId, name, expectedSha)) {
        throw StateError('Could not save $packId/$name');
      }
      completed++;
      downloadedBytes += bytes.length;
      onProgress?.call(VoicePackProgress(
        completedFiles: completed,
        totalFiles: files.length,
        downloadedBytes: downloadedBytes,
        totalBytes: totalBytes,
        currentFile: name,
        skipped: false,
      ));
    }
    if (files.isNotEmpty && cancelToken?.isCancelled != true) {
      final version = (manifest['version'] ?? '1').toString();
      await storeVoicePackFile(packId, kVoicePackCompleteMarker,
          Uint8List.fromList(utf8.encode(version)));
    }
  }

  /// One clip from the cloud, saved so it also plays offline afterwards.
  Future<Uint8List?> fetchClip(String packId, String filename) async {
    try {
      final resp = await _dio.get<List<int>>(
        '/api/voice-packs/$packId/file/$filename',
        options: await _authOptions(responseType: ResponseType.bytes),
      );
      final data = resp.data;
      if (data == null || data.isEmpty) return null;
      final bytes = Uint8List.fromList(data);
      await storeVoicePackFile(packId, filename, bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Removes a downloaded pack from local storage (APK folder or Web cache).
  Future<void> removePack(String packId) => deleteVoicePack(packId);
}
