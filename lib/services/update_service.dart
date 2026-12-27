import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_config.dart';
import '../data/repository.dart';

/// Parsed representation of the remote `version.json` file.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersionCode,
    required this.versionName,
    required this.apkUrl,
    this.sha256,
    this.notes = '',
    this.mandatory = false,
  });

  final int latestVersionCode;
  final String versionName;
  final String apkUrl;
  final String? sha256;
  final String notes;

  /// Note: Even if `mandatory` is true in `version.json`, the AAC app never
  /// blocks basic communication; the update dialog is always dismissible.
  final bool mandatory;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawCode = json['latestVersionCode'];
    final code = rawCode is int
        ? rawCode
        : int.tryParse(rawCode?.toString() ?? '') ?? 0;
    final rawSha = json['sha256']?.toString().trim();
    return AppUpdateInfo(
      latestVersionCode: code,
      versionName: (json['versionName'] ?? '').toString().trim(),
      apkUrl: (json['apkUrl'] ?? '').toString().trim(),
      sha256: (rawSha == null ||
              rawSha.isEmpty ||
              rawSha == 'optional-checksum')
          ? null
          : rawSha,
      notes: (json['notes'] ?? '').toString().trim(),
      mandatory: json['mandatory'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'latestVersionCode': latestVersionCode,
        'versionName': versionName,
        'apkUrl': apkUrl,
        if (sha256 != null) 'sha256': sha256,
        'notes': notes,
        'mandatory': mandatory,
      };
}

/// Outcome of checking `version.json`.
enum UpdateCheckStatus {
  /// A newer version (`latestVersionCode > currentVersionCode`) is available.
  updateAvailable,

  /// The installed app is already up to date (`latestVersionCode <= currentVersionCode`).
  upToDate,

  /// Offline, timed out, throttled (checked within 24h), or invalid URL.
  skippedOrFailed,

  /// The internet works, but the server has no usable `version.json`.
  serverUnavailable,
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.updateInfo,
    this.currentVersionCode,
  });

  const UpdateCheckResult.skipped()
      : status = UpdateCheckStatus.skippedOrFailed,
        updateInfo = null,
        currentVersionCode = null;

  final UpdateCheckStatus status;
  final AppUpdateInfo? updateInfo;
  final int? currentVersionCode;

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable && updateInfo != null;
}

/// Outcome of downloading, verifying, and launching the APK installer.
enum UpdateInstallStatus {
  /// APK downloaded, verified, and handed to the system package installer.
  installerLaunched,

  /// User cancelled the download.
  cancelled,

  /// Downloaded file's SHA-256 did not match `version.json`.
  checksumMismatch,

  /// Android "Install unknown apps" permission was denied.
  permissionDenied,

  /// Network error, non-HTTPS URL, or filesystem error during download.
  failed,
}

class UpdateInstallResult {
  const UpdateInstallResult({
    required this.status,
    this.messageAm,
    this.apkPath,
  });

  final UpdateInstallStatus status;
  final String? messageAm;
  final String? apkPath;

  bool get isSuccess => status == UpdateInstallStatus.installerLaunched;
}

/// Standard Amharic messages for the update flow.
class UpdateMessagesAm {
  static const String upToDate = 'መተግበሪያው ወቅታዊ ነው';
  static const String dialogTitle = 'አዲስ ስሪት አለ';
  static const String downloadNow = 'አሁን አውርድ';
  static const String later = 'በኋላ';
  static const String cancel = 'ሰርዝ';
  static const String downloadFailed = 'ማውረድ አልተሳካም። እባክዎ በኋላ ይሞክሩ።';
  static const String checksumFailed =
      'የፋይሉ ትክክለኛነት ማረጋገጫ (SHA-256) አልተሳካም። ማውረድ አልተሳካም። እባክዎ በኋላ ይሞክሩ።';
  static const String installPermissionExplanation =
      'አዲሱን የመተግበሪያ ስሪት ለመጫን "ያልታወቁ መተግበሪያዎችን መጫን" (Install unknown apps) ፍቃድ ያስፈልጋል።';
  static const String checkInSettingsLabel = 'ማሻሻያ ይፈልጉ (Check for update)';

  static String downloadingProgress(int percent) =>
      'በማውረድ ላይ... ${percent.clamp(0, 100)}%';
}

/// Handles checking for app updates, downloading the APK over HTTPS,
/// verifying SHA-256 checksums, requesting Android install permissions,
/// and cleaning up temporary APK files.
class UpdateService {
  UpdateService({
    required Repository repository,
    Dio? dio,
    String updateJsonUrl = kUpdateJsonUrl,
    DateTime Function()? clock,
    Future<int> Function()? getCurrentVersionCode,
    Future<Directory> Function()? getTempDirectory,
    Future<bool> Function()? requestInstallPermission,
    Future<bool> Function(String apkPath)? openApkInstaller,
    this.deleteApkImmediatelyAfterLaunch = false,
    this.retryDelay = const Duration(seconds: 3),
  })  : _repo = repository,
        _hasCustomDio = dio != null,
        _hasCustomTempDir = getTempDirectory != null,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: kUpdateCheckTimeout,
                sendTimeout: kUpdateCheckTimeout,
              ),
            ),
        _updateJsonUrl = updateJsonUrl,
        _clock = clock ?? DateTime.now,
        _getCurrentVersionCode =
            getCurrentVersionCode ?? _defaultGetCurrentVersionCode,
        _getTempDirectory = getTempDirectory ?? getTemporaryDirectory,
        _requestInstallPermission =
            requestInstallPermission ?? _defaultRequestInstallPermission,
        _openApkInstaller = openApkInstaller ?? _defaultOpenApkInstaller;

  final Repository _repo;
  final bool _hasCustomDio;
  final bool _hasCustomTempDir;
  final Dio _dio;
  final String _updateJsonUrl;
  final DateTime Function() _clock;
  final Future<int> Function() _getCurrentVersionCode;
  final Future<Directory> Function() _getTempDirectory;
  final Future<bool> Function() _requestInstallPermission;
  final Future<bool> Function(String apkPath) _openApkInstaller;

  /// When true (useful in tests), deletes the downloaded APK immediately after
  /// `openApkInstaller` succeeds; on real devices it is also cleaned up on next launch.
  final bool deleteApkImmediatelyAfterLaunch;

  /// Pause before continuing a download whose connection dropped.
  final Duration retryDelay;

  /// Gives up after this many drops in a row without receiving anything.
  static const int _maxStalledAttempts = 5;

  static const String keyLastUpdateCheckAt = 'update_last_check_at';
  static const String keyPendingCleanupApkPath = 'update_pending_apk_path';
  static const String keyInstalledVersionCode = 'update_installed_version_code';
  static const String keyInstalledVersionName = 'update_installed_version_name';

  /// Validates that [url] is a well-formed `https://` URL.
  static bool isSecureHttpsUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty;
  }

  static Future<int> _defaultGetCurrentVersionCode() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return int.tryParse(info.buildNumber.trim()) ?? 1;
    } catch (_) {
      return 1;
    }
  }

  Future<int> _resolveCurrentVersionCode() async {
    final pkgCode = await _getCurrentVersionCode();
    // A real install is reported by the package itself. The stored value is only
    // for the simulated update on web; phones may hold a stale one from a
    // cancelled install, so it is ignored there.
    if (!kIsWeb) return pkgCode;
    final storedStr = await _repo.getSetting(keyInstalledVersionCode);
    final storedCode = int.tryParse(storedStr ?? '') ?? 0;
    return storedCode > pkgCode ? storedCode : pkgCode;
  }

  /// Returns the human-readable installed version name (e.g. "1.0.0" or "1.0.1").
  Future<String> getInstalledVersionName() async {
    final storedName =
        kIsWeb ? await _repo.getSetting(keyInstalledVersionName) : null;
    if (storedName != null && storedName.trim().isNotEmpty) {
      return storedName.trim();
    }
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return '1.0.0';
    }
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        return info.version.trim();
      }
    } catch (_) {}
    return '1.0.0';
  }

  static Future<bool> _defaultRequestInstallPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }
    try {
      final status = await Permission.requestInstallPackages.status;
      if (status.isGranted) return true;
      final requested = await Permission.requestInstallPackages.request();
      return requested.isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _defaultOpenApkInstaller(String apkPath) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }
    try {
      final ok = await const MethodChannel('et.aac/device')
          .invokeMethod<bool>('installApk', {'path': apkPath});
      if (ok == true) return true;
    } catch (_) {}
    try {
      final result = await OpenFilex.open(
        apkPath,
        type: 'application/vnd.android.package-archive',
      );
      return result.type == ResultType.done;
    } catch (_) {
      return false;
    }
  }

  /// Deletes any previously downloaded APK files from the temporary directory.
  /// Safe to call on every app launch; never throws.
  Future<void> cleanupOldDownloadedApks() async {
    try {
      final savedPath = await _repo.getSetting(keyPendingCleanupApkPath);
      if (savedPath != null && savedPath.isNotEmpty) {
        final f = File(savedPath);
        if (f.existsSync()) {
          f.deleteSync();
        }
        await _repo.saveSetting(keyPendingCleanupApkPath, '');
      }

      if (_hasCustomTempDir || (savedPath != null && savedPath.isNotEmpty)) {
        final tempDir = await _getTempDirectory();
        if (tempDir.existsSync()) {
          for (final entity in tempDir.listSync()) {
            if (entity is File &&
                p.basename(entity.path).startsWith('ethiopian_aac_update_') &&
                entity.path.endsWith('.apk')) {
              try {
                entity.deleteSync();
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {
      // Ignore cleanup errors silently.
    }
  }

  /// Whether silent background update polling should run automatically (real Android builds only).
  bool get isRealDeviceAutoCheckEnabled =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_hasCustomDio &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  /// Runs in the background after the home screen loads, at most once every 24 hours.
  /// Never throws and never blocks the UI.
  Future<UpdateCheckResult> checkForUpdateInBackground() async {
    await cleanupOldDownloadedApks();

    try {
      final lastCheckStr = await _repo.getSetting(keyLastUpdateCheckAt);
      final now = _clock().toUtc();
      if (lastCheckStr != null && lastCheckStr.isNotEmpty) {
        final lastCheck = DateTime.tryParse(lastCheckStr)?.toUtc();
        if (lastCheck != null &&
            now.difference(lastCheck) < kAutoUpdateCheckInterval) {
          return const UpdateCheckResult.skipped();
        }
      }

      final result = await checkForUpdate(isManual: false);
      if (result.status == UpdateCheckStatus.upToDate ||
          result.status == UpdateCheckStatus.updateAvailable) {
        await _repo.saveSetting(keyLastUpdateCheckAt, now.toIso8601String());
      }
      return result;
    } catch (_) {
      return const UpdateCheckResult.skipped();
    }
  }

  /// Checks `version.json` on demand or from the background checker.
  /// Enforces HTTPS and a 10-second timeout. Returns [UpdateCheckResult.skipped]
  /// if offline or if any error occurs.
  Future<UpdateCheckResult> checkForUpdate({bool isManual = true}) async {
    if (!isSecureHttpsUrl(_updateJsonUrl)) {
      return const UpdateCheckResult.skipped();
    }
    final isFlutterTestEnv =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (!_hasCustomDio &&
        (isFlutterTestEnv ||
            Uri.tryParse(_updateJsonUrl)?.host.toUpperCase() == 'YOUR-HOST')) {
      if (isManual) {
        final currentCode = await _resolveCurrentVersionCode();
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersionCode: currentCode,
        );
      }
      return const UpdateCheckResult.skipped();
    }

    try {
      final baseUri = Uri.parse(_updateJsonUrl);
      final checkUrl = _hasCustomDio
          ? _updateJsonUrl
          : baseUri.replace(
              queryParameters: {
                ...baseUri.queryParameters,
                't': _clock().millisecondsSinceEpoch.toString(),
              },
            ).toString();
      final response = await _dio.get<dynamic>(
        checkUrl,
        options: Options(
          responseType: ResponseType.plain,
          sendTimeout: kUpdateCheckTimeout,
          receiveTimeout: kUpdateCheckTimeout,
          headers: _hasCustomDio
              ? null
              : const {
                  'Cache-Control': 'no-cache',
                  'Pragma': 'no-cache',
                },
        ),
      );

      if (response.statusCode != 200 || response.data == null) {
        return const UpdateCheckResult.skipped();
      }

      final Map<String, dynamic> decoded;
      if (response.data is Map<String, dynamic>) {
        decoded = response.data as Map<String, dynamic>;
      } else if (response.data is Map) {
        decoded = Map<String, dynamic>.from(response.data as Map);
      } else {
        decoded = jsonDecode(
            response.data.toString().replaceFirst('\uFEFF', ''))
            as Map<String, dynamic>;
      }

      final updateInfo = AppUpdateInfo.fromJson(decoded);
      if (updateInfo.latestVersionCode <= 0 ||
          !isSecureHttpsUrl(updateInfo.apkUrl)) {
        return const UpdateCheckResult.skipped();
      }

      final currentCode = await _resolveCurrentVersionCode();
      final now = _clock().toUtc();
      await _repo.saveSetting(keyLastUpdateCheckAt, now.toIso8601String());

      if (updateInfo.latestVersionCode > currentCode) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.updateAvailable,
          updateInfo: updateInfo,
          currentVersionCode: currentCode,
        );
      } else {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          updateInfo: updateInfo,
          currentVersionCode: currentCode,
        );
      }
    } on DioException catch (e) {
      // A bad response means we reached the server, so the internet is fine.
      return e.type == DioExceptionType.badResponse
          ? const UpdateCheckResult(status: UpdateCheckStatus.serverUnavailable)
          : const UpdateCheckResult.skipped();
    } catch (_) {
      // Anything else here means the server sent something unreadable.
      return const UpdateCheckResult(
          status: UpdateCheckStatus.serverUnavailable);
    }
  }

  /// Computes the lowercase hex SHA-256 digest of [file].
  static Future<String> computeFileSha256(File file) async {
    if (!kIsWeb) {
      return Isolate.run(() => _computeFileSha256Sync(file.path));
    }
    return _computeFileSha256Sync(file.path);
  }

  static String _computeFileSha256Sync(String path) {
    // Read in small pieces so a large APK is never held in memory.
    late final Digest digest;
    final input = sha256.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback((d) => digest = d.single),
    );
    final reader = File(path).openSync();
    try {
      final buffer = Uint8List(64 * 1024);
      int read;
      while ((read = reader.readIntoSync(buffer)) > 0) {
        input.add(Uint8List.sublistView(buffer, 0, read));
      }
    } finally {
      reader.closeSync();
    }
    input.close();
    return digest.toString().toLowerCase();
  }

  static const int _writeBufferBytes = 256 * 1024;
  static const int _parallelThresholdBytes = 2 * 1024 * 1024;
  static const int _parallelConnections = 6;

  /// Probes whether [url] supports HTTP byte-range requests and is large enough
  /// to benefit from parallel chunked downloading. Returns total bytes or null.
  Future<int?> _probeParallelSupport(
    String url,
    CancelToken? cancelToken,
  ) async {
    if (_hasCustomDio) return null;
    try {
      final resp = await _dio.head<void>(
        url,
        cancelToken: cancelToken,
        options: Options(
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final acceptRanges =
          resp.headers.value('accept-ranges')?.toLowerCase() ?? '';
      if (!acceptRanges.contains('bytes')) return null;
      final len = int.tryParse(
          resp.headers.value(Headers.contentLengthHeader) ?? '');
      if (len == null || len < _parallelThresholdBytes) return null;
      return len;
    } catch (_) {
      return null;
    }
  }

  /// Downloads [url] into [file] using [_parallelConnections] concurrent byte
  /// range requests.
  Future<int> _downloadParallel(
    String url,
    File file,
    int total, {
    void Function(int percent)? onProgressPercent,
    CancelToken? cancelToken,
  }) async {
    final raf = file.openSync(mode: FileMode.write);
    raf.truncateSync(total);

    var received = 0;
    var lastPercent = -1;

    void reportProgress(int delta) {
      received += delta;
      final pct = ((received / total) * 100).round().clamp(0, 100);
      if (pct != lastPercent) {
        lastPercent = pct;
        onProgressPercent?.call(pct);
      }
    }

    final chunkSize = (total + _parallelConnections - 1) ~/ _parallelConnections;
    final ranges = <(int, int)>[];
    for (var i = 0; i < _parallelConnections; i++) {
      final start = i * chunkSize;
      if (start >= total) break;
      final end = (start + chunkSize - 1).clamp(start, total - 1);
      ranges.add((start, end));
    }

    try {
      await Future.wait(ranges.map((range) async {
        final rangeStart = range.$1;
        final rangeEnd = range.$2;
        var cursor = rangeStart;
        var stalled = 0;

        while (cursor <= rangeEnd) {
          final before = cursor;
          try {
            final response = await _dio.get<ResponseBody>(
              url,
              cancelToken: cancelToken,
              options: Options(
                responseType: ResponseType.stream,
                receiveTimeout: const Duration(seconds: 60),
                headers: {'range': 'bytes=$cursor-$rangeEnd'},
              ),
            );
            final body = response.data;
            if (body == null || response.statusCode != 206) {
              throw DioException.badResponse(
                statusCode: response.statusCode ?? 0,
                requestOptions: response.requestOptions,
                response: response,
              );
            }

            final buffer = BytesBuilder(copy: false);
            var writeOffset = cursor;

            void flushBuffer() {
              if (buffer.isEmpty) return;
              final bytes = buffer.takeBytes();
              raf.setPositionSync(writeOffset);
              raf.writeFromSync(bytes);
              writeOffset += bytes.length;
            }

            try {
              await for (final chunk in body.stream) {
                if (cancelToken != null && cancelToken.isCancelled) {
                  throw DioException.requestCancelled(
                    requestOptions: response.requestOptions,
                    reason: 'Cancelled by user',
                  );
                }
                final remaining = rangeEnd - cursor + 1;
                if (remaining <= 0) break;
                final slice = chunk.length > remaining
                    ? Uint8List.sublistView(chunk, 0, remaining)
                    : chunk;
                buffer.add(slice);
                cursor += slice.length;
                reportProgress(slice.length);
                if (buffer.length >= _writeBufferBytes) {
                  flushBuffer();
                }
              }
            } finally {
              flushBuffer();
            }
          } catch (e) {
            final cancelled = cancelToken?.isCancelled ?? false;
            final refused =
                e is DioException && e.type == DioExceptionType.badResponse;
            if (cancelled || refused || e is FileSystemException) rethrow;
            stalled = cursor > before ? 0 : stalled + 1;
            if (stalled >= _maxStalledAttempts) rethrow;
            await Future<void>.delayed(retryDelay);
          }
        }
      }));
      raf.flushSync();
      return received;
    } finally {
      raf.closeSync();
    }
  }

  /// Streams [url] into [file] and returns the number of bytes written. When
  /// the connection drops it asks only for the missing part and appends it.
  Future<int> _downloadWithResume(
    String url,
    File file, {
    void Function(int percent)? onProgressPercent,
    CancelToken? cancelToken,
  }) async {
    var received = 0;
    var total = -1;
    var stalled = 0;
    var lastPercent = -1;
    while (true) {
      final before = received;
      try {
        final response = await _dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            // Longest silence tolerated before the download is retried.
            receiveTimeout: const Duration(seconds: 60),
            headers: received > 0 ? {'range': 'bytes=$received-'} : null,
          ),
        );
        final body = response.data;
        final resumed = response.statusCode == 206;
        if (body == null || (response.statusCode != 200 && !resumed)) {
          throw DioException.badResponse(
            statusCode: response.statusCode ?? 0,
            requestOptions: response.requestOptions,
            response: response,
          );
        }
        // A server that ignores the range sends the whole file again.
        if (!resumed) received = 0;
        final length = int.tryParse(
            body.headers[Headers.contentLengthHeader]?.firstOrNull ?? '');
        if (length != null) total = received + length;

        // Write buffered chunks to disk; the APK can be hundreds of MB.
        final output = file.openSync(
            mode: received > 0 ? FileMode.append : FileMode.write);
        final buffer = BytesBuilder(copy: false);
        try {
          await for (final chunk in body.stream) {
            if (cancelToken != null && cancelToken.isCancelled) {
              throw DioException.requestCancelled(
                requestOptions: response.requestOptions,
                reason: 'Cancelled by user',
              );
            }
            buffer.add(chunk);
            received += chunk.length;
            if (buffer.length >= _writeBufferBytes) {
              output.writeFromSync(buffer.takeBytes());
            }
            if (total > 0) {
              final pct = ((received / total) * 100).round().clamp(0, 100);
              if (pct != lastPercent) {
                lastPercent = pct;
                onProgressPercent?.call(pct);
              }
            }
          }
          output.flushSync();
        } finally {
          if (buffer.isNotEmpty) {
            output.writeFromSync(buffer.takeBytes());
          }
          output.closeSync();
        }
        if (total <= 0 || received >= total) return received;
        throw const HttpException('Download ended early');
      } catch (e) {
        final cancelled = cancelToken?.isCancelled ?? false;
        final refused =
            e is DioException && e.type == DioExceptionType.badResponse;
        if (cancelled || refused || e is FileSystemException) rethrow;
        stalled = received > before ? 0 : stalled + 1;
        if (stalled >= _maxStalledAttempts) rethrow;
        await Future<void>.delayed(retryDelay);
      }
    }
  }

  /// Downloads the APK from [updateInfo.apkUrl] to the temporary directory,
  /// verifies its SHA-256 checksum (if provided), requests install permission,
  /// and opens the Android package installer.
  ///
  /// Does not touch any user data (SQLite database, registration, trial dates,
  /// custom vocabulary, or settings).
  Future<UpdateInstallResult> downloadAndInstallApk({
    required AppUpdateInfo updateInfo,
    void Function(int percent)? onProgressPercent,
    CancelToken? cancelToken,
  }) async {
    if (!isSecureHttpsUrl(updateInfo.apkUrl)) {
      return const UpdateInstallResult(
        status: UpdateInstallStatus.failed,
        messageAm: UpdateMessagesAm.downloadFailed,
      );
    }

    // Demo / Preview mode when `kUpdateJsonUrl` / `apkUrl` still uses the
    // placeholder `YOUR-HOST` (or when previewing on Web where APK files cannot be installed):
    // Simulates the download progress bar (0% -> 100%) and cancel button so
    // the user can test the full UI flow before hosting a live `version.json`.
    final isPlaceholderHost =
        Uri.tryParse(updateInfo.apkUrl)?.host.toUpperCase() == 'YOUR-HOST';
    if (!_hasCustomDio && (isPlaceholderHost || kIsWeb)) {
      onProgressPercent?.call(0);
      const steps = [15, 30, 45, 60, 75, 90, 100];
      for (final pct in steps) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (cancelToken != null && cancelToken.isCancelled) {
          return const UpdateInstallResult(
            status: UpdateInstallStatus.cancelled,
          );
        }
        onProgressPercent?.call(pct);
      }
      final hasPermission = await _requestInstallPermission();
      if (!hasPermission) {
        return const UpdateInstallResult(
          status: UpdateInstallStatus.permissionDenied,
          messageAm: UpdateMessagesAm.installPermissionExplanation,
        );
      }
      await _repo.saveSetting(
        keyInstalledVersionCode,
        updateInfo.latestVersionCode.toString(),
      );
      await _repo.saveSetting(keyInstalledVersionName, updateInfo.versionName);
      return const UpdateInstallResult(
        status: UpdateInstallStatus.installerLaunched,
      );
    }

    File? apkFile;
    try {
      final tempDir = await _getTempDirectory();
      if (!tempDir.existsSync()) {
        tempDir.createSync(recursive: true);
      }

      final safeVersion =
          updateInfo.versionName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final filePath = p.join(
        tempDir.path,
        'ethiopian_aac_update_${safeVersion}_${updateInfo.latestVersionCode}.apk',
      );
      apkFile = File(filePath);
      final expectedSha = updateInfo.sha256?.trim().toLowerCase();
      var alreadyVerified = false;
      if (apkFile.existsSync()) {
        if (expectedSha != null &&
            expectedSha.isNotEmpty &&
            await computeFileSha256(apkFile) == expectedSha) {
          alreadyVerified = true;
        } else {
          apkFile.deleteSync();
        }
      }

      if (!alreadyVerified) {
        onProgressPercent?.call(0);

        final parallelTotal =
            await _probeParallelSupport(updateInfo.apkUrl, cancelToken);
        final receivedBytes = parallelTotal != null
            ? await _downloadParallel(
                updateInfo.apkUrl,
                apkFile,
                parallelTotal,
                onProgressPercent: onProgressPercent,
                cancelToken: cancelToken,
              )
            : await _downloadWithResume(
                updateInfo.apkUrl,
                apkFile,
                onProgressPercent: onProgressPercent,
                cancelToken: cancelToken,
              );

        if (receivedBytes == 0) {
          apkFile.deleteSync();
          return const UpdateInstallResult(
            status: UpdateInstallStatus.failed,
            messageAm: UpdateMessagesAm.downloadFailed,
          );
        }

        // Verify optional SHA-256 checksum before installing
        if (expectedSha != null && expectedSha.isNotEmpty) {
          final actualSha = await computeFileSha256(apkFile);
          if (actualSha != expectedSha) {
            if (apkFile.existsSync()) {
              apkFile.deleteSync();
            }
            return const UpdateInstallResult(
              status: UpdateInstallStatus.checksumMismatch,
              messageAm: UpdateMessagesAm.checksumFailed,
            );
          }
        }
      }

      onProgressPercent?.call(100);

      // Check / request Android 8+ "Install unknown apps" permission
      final hasPermission = await _requestInstallPermission();
      if (!hasPermission) {
        return const UpdateInstallResult(
          status: UpdateInstallStatus.permissionDenied,
          messageAm: UpdateMessagesAm.installPermissionExplanation,
        );
      }

      // Record APK path so it is cleaned up on next launch (or immediately if configured)
      await _repo.saveSetting(keyPendingCleanupApkPath, apkFile.path);

      final opened = await _openApkInstaller(apkFile.path);
      if (!opened) {
        return const UpdateInstallResult(
          status: UpdateInstallStatus.failed,
          messageAm: UpdateMessagesAm.downloadFailed,
        );
      }

      // Opening the installer does not mean the user finished installing, so the
      // new version is not recorded here.
      if (deleteApkImmediatelyAfterLaunch && apkFile.existsSync()) {
        try {
          apkFile.deleteSync();
          await _repo.saveSetting(keyPendingCleanupApkPath, '');
        } catch (_) {}
      }

      return UpdateInstallResult(
        status: UpdateInstallStatus.installerLaunched,
        apkPath: apkFile.path,
      );
    } on DioException catch (e) {
      if (apkFile != null && apkFile.existsSync()) {
        try {
          apkFile.deleteSync();
        } catch (_) {}
      }
      if (CancelToken.isCancel(e)) {
        return const UpdateInstallResult(
          status: UpdateInstallStatus.cancelled,
        );
      }
      return const UpdateInstallResult(
        status: UpdateInstallStatus.failed,
        messageAm: UpdateMessagesAm.downloadFailed,
      );
    } catch (_) {
      if (apkFile != null && apkFile.existsSync()) {
        try {
          apkFile.deleteSync();
        } catch (_) {}
      }
      return const UpdateInstallResult(
        status: UpdateInstallStatus.failed,
        messageAm: UpdateMessagesAm.downloadFailed,
      );
    }
  }
}
