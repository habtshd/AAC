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

  static const int _maxAttempts = 5;
  static const int _poolSize = 8;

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

  /// How long to wait after failed [attempt] (1-based). A 429 waits as long as
  /// the server asks, up to a minute.
  static Duration _backoff(int attempt, [DioException? error]) {
    final factor = 1 << (attempt - 1);
    if (error?.response?.statusCode == 429) {
      final asked =
          int.tryParse(error!.response!.headers.value('retry-after') ?? '');
      return Duration(seconds: (asked ?? 2 * factor).clamp(1, 60));
    }
    return Duration(milliseconds: 300 * factor);
  }

  /// Waits, but throws at once when [cancel] fires.
  static Future<void> _pause(Duration time, CancelToken cancel) async {
    await Future.any<void>([Future<void>.delayed(time), cancel.whenCancel]);
    _throwIfCancelled(cancel);
  }

  static void _throwIfCancelled(CancelToken cancel) {
    final error = cancel.cancelError;
    if (error != null) throw error;
  }

  Future<Response<dynamic>> _getManifest(
      String packId, Options options, CancelToken cancel) async {
    for (var attempt = 1;; attempt++) {
      _throwIfCancelled(cancel);
      try {
        return await _dio.get<dynamic>(
          '/api/voice-packs/$packId/manifest',
          options: options,
          cancelToken: cancel,
        );
      } on DioException catch (e) {
        if (attempt >= _maxAttempts || !_isRetryableDioError(e)) rethrow;
        await _pause(_backoff(attempt, e), cancel);
      }
    }
  }

  /// Downloads one clip and returns it with the hash the saved file must have.
  ///
  /// Two separate downloads with the same unexpected content mean the manifest
  /// is out of date, so that content is accepted. Differing content is a
  /// damaged transfer and is retried.
  Future<(Uint8List, String)> _downloadClip(
    String packId,
    String name,
    String expectedSha, {
    required int pass,
    required Options options,
    required CancelToken cancel,
  }) async {
    final unexpected = <String>{};
    var bustCache = pass > 0;
    for (var attempt = 1;; attempt++) {
      _throwIfCancelled(cancel);
      Object error;
      try {
        final resp = await _dio.get<List<int>>(
          '/api/voice-packs/$packId/file/$name',
          queryParameters: {
            // Clips are cached for a year: the hash gets past an older recording.
            if (expectedSha.isNotEmpty) 'v': expectedSha,
            // Gets past a damaged copy cached under that hash.
            if (bustCache) 'r': pass * _maxAttempts + attempt,
          },
          options: options,
          cancelToken: cancel,
        );
        final bytes = Uint8List.fromList(resp.data ?? const []);
        final type = resp.headers.value(Headers.contentTypeHeader) ?? '';
        if (bytes.isEmpty) {
          error = StateError('Empty audio received for $packId/$name');
        } else {
          final sha =
              expectedSha.isEmpty ? '' : sha256.convert(bytes).toString();
          if (sha == expectedSha) return (bytes, sha);
          // A Wi-Fi sign-in page is the same every time but is not a clip.
          final isPage = type.contains('text/') || type.contains('json');
          if (!isPage && !unexpected.add(sha)) return (bytes, sha);
          error = StateError('Checksum mismatch for $packId/$name');
        }
        bustCache = true;
      } on DioException catch (e) {
        if (!_isRetryableDioError(e)) rethrow;
        error = e;
      }
      if (attempt >= _maxAttempts) throw error;
      await _pause(
          _backoff(attempt, error is DioException ? error : null), cancel);
    }
  }

  /// Downloads every missing/changed MP3 in [packId] for offline playback.
  ///
  /// Requires an active PRO (or admin) Bearer token from [_authTokenProvider].
  /// Skips files already stored with the same content, so interrupted downloads
  /// resume and updates only fetch the changed clips.
  ///
  /// Several clips download at once. A clip that fails is tried again after the
  /// others; if it still fails its first error is thrown and the pack is not
  /// marked complete. Throws the cancel error when [cancelToken] is cancelled.
  Future<void> downloadPack(
    String packId, {
    void Function(VoicePackProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    // Stops every worker: on user cancel, or on an error that ends the pack.
    final stop = CancelToken();
    if (cancelToken != null) {
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;
      cancelToken.whenCancel.then((e) => stop.cancel(e.error));
    }

    final auth = await _authOptions();
    final manifestResp = await _getManifest(
        packId, auth.copyWith(responseType: ResponseType.plain), stop);
    final clipOptions = auth.copyWith(responseType: ResponseType.bytes);
    final raw = manifestResp.data;
    final manifest = raw is Map<String, dynamic>
        ? raw
        : jsonDecode(raw.toString()) as Map<String, dynamic>;
    final files = (manifest['files'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final totalBytes = (manifest['totalBytes'] as num?)?.toInt() ?? 0;

    var completed = 0;
    var downloadedBytes = 0;
    // Clips lost in a row to the connection or storage, not to the clip itself.
    var outage = 0;
    Object? fatal;
    StackTrace? fatalStack;
    final firstErrors = <String, (Object, StackTrace)>{};

    Future<List<Map<String, dynamic>>> runPass(
        List<Map<String, dynamic>> queue, int pass) async {
      final failed = <Map<String, dynamic>>[];
      var next = 0;

      Future<void> worker() async {
        while (!stop.isCancelled && next < queue.length) {
          final entry = queue[next++];
          final name = (entry['name'] ?? '').toString();
          final size = (entry['size'] as num?)?.toInt() ?? 0;
          final expectedSha = (entry['sha256'] ?? '').toString();
          if (name.isEmpty) continue;

          var received = size;
          var saving = false;
          final bool skipped;
          try {
            skipped = await _isStored(packId, name, expectedSha);
            if (!skipped) {
              final (bytes, sha) = await _downloadClip(
                packId,
                name,
                expectedSha,
                pass: pass,
                options: clipOptions,
                cancel: stop,
              );
              _throwIfCancelled(stop);
              saving = true;
              await storeVoicePackFile(packId, name, bytes);
              if (!await _isStored(packId, name, sha)) {
                throw StateError('Could not save $packId/$name');
              }
              if (size == 0) received = bytes.length;
              outage = 0;
            }
          } catch (e, stack) {
            if (stop.isCancelled) return;
            final first = firstErrors.putIfAbsent(name, () => (e, stack));
            failed.add(entry);
            final code = e is DioException ? e.response?.statusCode : null;
            final denied = code == 401 || code == 403;
            if (saving || (e is DioException && _isRetryableDioError(e))) {
              outage++;
            }
            // Offline, server down or storage full: more clips will not help.
            if (denied || outage >= _poolSize) {
              fatal = denied ? e : first.$1;
              fatalStack = denied ? stack : first.$2;
              stop.cancel();
              return;
            }
            continue;
          }
          if (stop.isCancelled) return;
          completed++;
          downloadedBytes += received;
          onProgress?.call(VoicePackProgress(
            completedFiles: completed,
            totalFiles: files.length,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes,
            currentFile: name,
            skipped: skipped,
          ));
        }
      }

      await Future.wait([for (var i = 0; i < _poolSize; i++) worker()]);
      if (fatal != null) Error.throwWithStackTrace(fatal!, fatalStack!);
      _throwIfCancelled(stop);
      return failed;
    }

    var failed = await runPass(files, 0);
    if (failed.isNotEmpty) failed = await runPass(failed, 1);
    if (failed.isNotEmpty) {
      final (error, stack) = firstErrors[failed.first['name'].toString()]!;
      Error.throwWithStackTrace(error, stack);
    }
    if (files.isNotEmpty) {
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
