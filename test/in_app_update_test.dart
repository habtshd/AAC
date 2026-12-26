import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app_config.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/trial_service.dart';
import 'package:ethiopian_aac/services/update_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/update_dialog.dart';

/// Fake Dio [HttpClientAdapter] for testing all update scenarios offline in unit/widget tests.
class FakeUpdateHttpAdapter implements HttpClientAdapter {
  FakeUpdateHttpAdapter({
    this.onRequest,
  });

  Future<ResponseBody> Function(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  )? onRequest;
  int requestCount = 0;

  static ResponseBody jsonResponse(String jsonStr, {int statusCode = 200}) {
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    return ResponseBody(
      Stream<Uint8List>.value(bytes),
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        Headers.contentLengthHeader: [bytes.length.toString()],
      },
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    if (onRequest != null) {
      return onRequest!(options, requestStream, cancelFuture);
    }
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'Offline',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final testCategories = [
    const Category(
      id: 1,
      slug: 'home',
      nameAm: 'መነሻ ገጽ',
      nameEn: 'Home',
      color: 0xFF0288D1,
      sortOrder: 0,
      icon: 'home',
    ),
  ];

  final testItems = [
    const Item(
      id: 1,
      categoryId: 1,
      slug: 'home.yes',
      labelAm: 'አዎ',
      labelEn: 'Yes',
      position: 0,
    ),
    const Item(
      id: 2,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      position: 1,
    ),
  ];

  Dio createFakeDio(FakeUpdateHttpAdapter adapter) {
    final dio = Dio();
    dio.httpClientAdapter = adapter;
    return dio;
  }

  group('In-App Update Checker Tests (No Google Play)', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('aac_update_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
        '1. No internet: skips silently on startup, shows no error, and never blocks AAC communication',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final adapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'No internet connection',
          );
        },
      );

      final updateService = UpdateService(
        repository: repo,
        dio: createFakeDio(adapter),
        updateJsonUrl: 'https://example.com/version.json',
        getCurrentVersionCode: () async => 1,
        getTempDirectory: () async => tempDir,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            tileRepositoryProvider.overrideWithValue(tileRepo),
            updateServiceProvider.overrideWithValue(updateService),
            categoriesProvider.overrideWith((ref) => testCategories),
            itemsProvider(1).overrideWith((ref) => testItems),
          ],
          child: const MaterialApp(home: CommunicatorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // No dialog or error is shown
      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.text(UpdateMessagesAm.dialogTitle), findsNothing);
      expect(find.byType(CommunicatorScreen), findsOneWidget);

      // Communication screen works 100% normally
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await tester.pumpAndSettle();
      expect(find.text('አዎ'), findsWidgets);
    });

    testWidgets(
        '2. Startup does NOT prompt download dialog on CommunicatorScreen; UpdateDialog is dismissible and checkForUpdateInBackground respects 24h throttle',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      DateTime fakeClock = DateTime.utc(2026, 11, 14, 12, 0);

      final versionJson = jsonEncode({
        'latestVersionCode': 2,
        'versionName': '1.0.1',
        'apkUrl': 'https://example.com/aac-1.0.1.apk',
        'sha256': 'optional-checksum',
        'notes': 'ማሻሻያ: አዲስ ድምፆች ተጨምረዋል',
        'mandatory': true, // Must STILL be dismissible!
      });

      final adapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          return FakeUpdateHttpAdapter.jsonResponse(versionJson);
        },
      );

      final updateService = UpdateService(
        repository: repo,
        dio: createFakeDio(adapter),
        updateJsonUrl: kUpdateJsonUrl,
        clock: () => fakeClock,
        getCurrentVersionCode: () async => 1,
        getTempDirectory: () async => tempDir,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            tileRepositoryProvider.overrideWithValue(tileRepo),
            updateServiceProvider.overrideWithValue(updateService),
            categoriesProvider.overrideWith((ref) => testCategories),
            itemsProvider(1).overrideWith((ref) => testItems),
          ],
          child: const MaterialApp(home: CommunicatorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Never prompt download dialog automatically when the app opens
      expect(find.byType(UpdateDialog), findsNothing);
      expect(adapter.requestCount, 0);

      // Verify 24-hour throttle on checkForUpdateInBackground directly
      final firstFuture = updateService.checkForUpdateInBackground();
      await tester.pump(const Duration(milliseconds: 20));
      final firstResult = await firstFuture;
      expect(firstResult.hasUpdate, isTrue);
      expect(adapter.requestCount, 1);

      // Show UpdateDialog manually and verify it's dismissible
      showAppUpdateDialog(
        tester.element(find.byType(CommunicatorScreen)),
        firstResult.updateInfo!,
      );
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(find.text('አዲስ ስሪት አለ'), findsOneWidget);
      expect(find.textContaining('1.0.1'), findsOneWidget);
      expect(find.text('ማሻሻያ: አዲስ ድምፆች ተጨምረዋል'), findsOneWidget);
      expect(find.text('አሁን አውርድ'), findsOneWidget);
      expect(find.text('በኋላ'), findsOneWidget);

      // Even though mandatory: true, tapping "በኋላ" dismisses the dialog so AAC is never blocked
      await tester.tap(find.byKey(const Key('update_later_button')));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateDialog), findsNothing);

      // Verify 24-hour throttle: checking again 2 hours later skips network call
      fakeClock = fakeClock.add(const Duration(hours: 2));
      final throttledFuture = updateService.checkForUpdateInBackground();
      await tester.pump(const Duration(milliseconds: 20));
      final throttledResult = await throttledFuture;
      expect(throttledResult.status, UpdateCheckStatus.skippedOrFailed);
      expect(adapter.requestCount, 1);

      // After 25 hours, background check runs again
      fakeClock = fakeClock.add(const Duration(hours: 23));
      final nextDayFuture = updateService.checkForUpdateInBackground();
      await tester.pump(const Duration(milliseconds: 20));
      final nextDayResult = await nextDayFuture;
      expect(nextDayResult.hasUpdate, isTrue);
      expect(adapter.requestCount, 2);
    });

    test(
        '3. Same version: background check reports upToDate with UpdateMessagesAm.upToDate',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final versionJson = jsonEncode({
        'latestVersionCode': 1,
        'versionName': '1.0.0',
        'apkUrl': 'https://example.com/aac-1.0.0.apk',
        'notes': 'የመጀመሪያ ስሪት',
        'mandatory': false,
      });

      final adapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          return FakeUpdateHttpAdapter.jsonResponse(versionJson);
        },
      );

      final updateService = UpdateService(
        repository: repo,
        dio: createFakeDio(adapter),
        updateJsonUrl: 'https://example.com/version.json',
        getCurrentVersionCode: () async => 1,
        getTempDirectory: () async => tempDir,
      );

      final result = await updateService.checkForUpdate(isManual: true);
      expect(result.status, UpdateCheckStatus.upToDate);
      expect(result.hasUpdate, isFalse);
      expect(UpdateMessagesAm.upToDate, 'መተግበሪያው ወቅታዊ ነው');
    });

    testWidgets(
        '4. Failed download, cancelled download, SHA-256 mismatch, and non-HTTPS URL handling',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);

      // 4a. Non-HTTPS URLs are rejected
      expect(UpdateService.isSecureHttpsUrl('http://insecure.com/app.apk'), isFalse);
      expect(UpdateService.isSecureHttpsUrl('https://secure.com/app.apk'), isTrue);

      // 4b. Failed download shows Amharic error message "ማውረድ አልተሳካም። እባክዎ በኋላ ይሞክሩ።"
      final failingAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'Download interrupted',
          );
        },
      );

      final failingService = UpdateService(
        repository: repo,
        dio: createFakeDio(failingAdapter),
        retryDelay: Duration.zero,
        getTempDirectory: () async => tempDir,
      );

      const updateInfo = AppUpdateInfo(
        latestVersionCode: 2,
        versionName: '1.0.1',
        apkUrl: 'https://example.com/aac-1.0.1.apk',
        notes: 'ማሻሻያ: አዲስ ድምፆች ተጨምረዋል',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            updateServiceProvider.overrideWithValue(failingService),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: UpdateDialog(updateInfo: updateInfo),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('update_download_now_button')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(
        find.text('ማውረድ አልተሳካም። እባክዎ በኋላ ይሞክሩ።'),
        findsOneWidget,
      );
    });

    test(
        '5. SHA-256 verification, cancel token, and successful update that preserves all user data',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final trialService = TrialService(
        repo,
        clock: () => DateTime.utc(2026, 11, 14),
      );

      // Pre-populate user data before update:
      // 1) Registration & 2-month (60-day) trial
      await trialService.registerUser(name: 'ሀብታሙ', phone: '0911223344');
      // 2) Custom vocabulary word added by user
      final customItemId = await repo.addCustomItem(
        categoryId: 1,
        labelAm: 'ዳቦ',
        labelEn: 'Bread',
      );
      // 3) User setting
      await repo.saveSetting('high_contrast', '1');

      // 5a. SHA-256 mismatch deletes file and does not launch installer
      final corruptedBytes = Uint8List.fromList(utf8.encode('corrupted-apk'));
      final wrongShaAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          return ResponseBody(
            Stream<Uint8List>.value(corruptedBytes),
            200,
            headers: {
              Headers.contentLengthHeader: [corruptedBytes.length.toString()],
            },
          );
        },
      );
      final wrongShaService = UpdateService(
        repository: repo,
        dio: createFakeDio(wrongShaAdapter),
        getTempDirectory: () async => tempDir,
      );
      final wrongShaResult = await wrongShaService.downloadAndInstallApk(
        updateInfo: const AppUpdateInfo(
          latestVersionCode: 2,
          versionName: '1.0.1',
          apkUrl: 'https://example.com/aac-1.0.1.apk',
          sha256: '0000000000000000000000000000000000000000000000000000000000000000',
        ),
      );
      expect(wrongShaResult.status, UpdateInstallStatus.checksumMismatch);
      expect(
        tempDir.listSync().whereType<File>().where((f) => f.path.endsWith('.apk')),
        isEmpty,
      );

      // 5b. Cancelled download returns cancelled status
      final cancelToken = CancelToken();
      final cancelAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          cancelToken.cancel('User cancelled');
          throw DioException.requestCancelled(
            requestOptions: options,
            reason: 'User cancelled',
          );
        },
      );
      final cancelService = UpdateService(
        repository: repo,
        dio: createFakeDio(cancelAdapter),
        getTempDirectory: () async => tempDir,
      );
      final cancelResult = await cancelService.downloadAndInstallApk(
        updateInfo: const AppUpdateInfo(
          latestVersionCode: 2,
          versionName: '1.0.1',
          apkUrl: 'https://example.com/aac-1.0.1.apk',
        ),
        cancelToken: cancelToken,
      );
      expect(cancelResult.status, UpdateInstallStatus.cancelled);

      // 5c. Successful download with valid SHA-256, progress reporting, installer launch, and cleanup
      final apkBytes = Uint8List.fromList(
        // Bigger than one checksum read, so hashing runs in several pieces.
        List<int>.generate(200 * 1024, (i) => i % 256),
      );
      final validSha256 = sha256.convert(apkBytes).toString();

      final downloadAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          final half = apkBytes.length ~/ 2;
          final stream = Stream<Uint8List>.fromIterable([
            Uint8List.sublistView(apkBytes, 0, half),
            Uint8List.sublistView(apkBytes, half),
          ]);
          return ResponseBody(
            stream,
            200,
            headers: {
              Headers.contentLengthHeader: [apkBytes.length.toString()],
            },
          );
        },
      );

      bool permissionRequested = false;
      String? launchedApkPath;

      final updateService = UpdateService(
        repository: repo,
        dio: createFakeDio(downloadAdapter),
        getTempDirectory: () async => tempDir,
        requestInstallPermission: () async {
          permissionRequested = true;
          return true;
        },
        openApkInstaller: (apkPath) async {
          launchedApkPath = apkPath;
          expect(File(apkPath).existsSync(), isTrue);
          return true;
        },
      );

      final updateInfo = AppUpdateInfo(
        latestVersionCode: 2,
        versionName: '1.0.1',
        apkUrl: 'https://example.com/aac-1.0.1.apk',
        sha256: validSha256,
        notes: 'ማሻሻያ: አዲስ ድምፆች ተጨምረዋል',
      );

      final recordedProgress = <int>[];
      final installResult = await updateService.downloadAndInstallApk(
        updateInfo: updateInfo,
        onProgressPercent: recordedProgress.add,
      );

      expect(installResult.isSuccess, isTrue);
      expect(permissionRequested, isTrue);
      expect(launchedApkPath, isNotNull);
      expect(recordedProgress, contains(50));
      expect(recordedProgress.last, 100);
      expect(
        UpdateMessagesAm.downloadingProgress(45),
        'በማውረድ ላይ... 45%',
      );
      // The installer only opened (the user may cancel it), so the app still
      // reports the old version and offers the update again. A stale value saved
      // by an older build is ignored too.
      await repo.saveSetting(UpdateService.keyInstalledVersionCode, '2');
      expect(await updateService.getInstalledVersionName(), '1.0.0');
      final againService = UpdateService(
        repository: repo,
        dio: createFakeDio(FakeUpdateHttpAdapter(
          onRequest: (options, _, __) async =>
              FakeUpdateHttpAdapter.jsonResponse(jsonEncode(updateInfo.toJson())),
        )),
        getCurrentVersionCode: () async => 1,
        getTempDirectory: () async => tempDir,
      );
      expect((await againService.checkForUpdate()).hasUpdate, isTrue);

      // Simulate next app launch after update -> old downloaded APK is deleted
      await updateService.cleanupOldDownloadedApks();
      expect(File(launchedApkPath!).existsSync(), isFalse);

      // Verify ALL user data is 100% preserved after the update:
      final postUpdateTrial = await trialService.loadAndCheckTrial();
      expect(postUpdateTrial.isRegistered, isTrue);
      expect(postUpdateTrial.name, 'ሀብታሙ');
      expect(postUpdateTrial.phone, '0911223344');
      expect(postUpdateTrial.remainingDays, 60);

      final customItem = await repo.getItem(customItemId);
      expect(customItem, isNotNull);
      expect(customItem!.labelAm, 'ዳቦ');
      expect(await repo.getSetting('high_contrast'), '1');
    });

    test('6. A dropped download continues from where it stopped', () async {
      final apk = Uint8List.fromList(List<int>.generate(1000, (i) => i % 256));
      final ranges = <Object?>[];
      final adapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          ranges.add(options.headers['range']);
          if (ranges.length == 1) {
            // Sends 300 bytes, then the connection breaks.
            return ResponseBody(
              () async* {
                yield Uint8List.sublistView(apk, 0, 300);
                throw const SocketException('dropped');
              }(),
              200,
              headers: {
                Headers.contentLengthHeader: ['1000'],
              },
            );
          }
          return ResponseBody(
            Stream<Uint8List>.value(Uint8List.sublistView(apk, 300)),
            206,
            headers: {
              Headers.contentLengthHeader: ['700'],
            },
          );
        },
      );
      final service = UpdateService(
        repository: InMemoryRepository(testCategories, [], testItems),
        dio: createFakeDio(adapter),
        getTempDirectory: () async => tempDir,
        requestInstallPermission: () async => true,
        openApkInstaller: (_) async => true,
        retryDelay: Duration.zero,
      );

      final result = await service.downloadAndInstallApk(
        updateInfo: AppUpdateInfo(
          latestVersionCode: 2,
          versionName: '1.0.1',
          apkUrl: 'https://example.com/aac-1.0.1.apk',
          sha256: sha256.convert(apk).toString(),
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(ranges, [null, 'bytes=300-']);
    });
  });
}
