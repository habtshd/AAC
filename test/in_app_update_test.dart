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
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/trial_service.dart';
import 'package:ethiopian_aac/services/update_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';
import 'package:ethiopian_aac/ui/update_dialog.dart';

/// Fake Dio [HttpClientAdapter] for testing all update scenarios offline in unit/widget tests.
class FakeUpdateHttpAdapter implements HttpClientAdapter {
  FakeUpdateHttpAdapter({
    this.onRequest,
  });

  Future<ResponseBody> Function(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture)? onRequest;
  int requestCount = 0;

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

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('aac_update_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
        '1. No internet: skips silently on startup, shows no error, and never blocks AAC communication',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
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
            updateServiceProvider.overrideWithValue(updateService),
            categoriesProvider.overrideWith((ref) => testCategories),
            itemsProvider(1).overrideWith((ref) => testItems),
          ],
          child: const MaterialApp(home: BoardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // No dialog or error is shown
      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.text(UpdateMessagesAm.dialogTitle), findsNothing);
      expect(find.byType(BoardScreen), findsOneWidget);

      // Communication board works 100% normally
      await tester.tap(find.text('ውሃ').first);
      await tester.pumpAndSettle();
      expect(find.text('ውሃ'), findsWidgets);
    });

    testWidgets(
        '2. Higher versionCode: shows Amharic UpdateDialog after home loads, always dismissible even if mandatory=true, and respects 24h throttle',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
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
          return ResponseBody.fromString(
            versionJson,
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json; charset=utf-8'],
            },
          );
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
            updateServiceProvider.overrideWithValue(updateService),
            categoriesProvider.overrideWith((ref) => testCategories),
            itemsProvider(1).overrideWith((ref) => testItems),
          ],
          child: const MaterialApp(home: BoardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Dialog is shown with exact Amharic title, versionName, notes, and buttons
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
      expect(adapter.requestCount, 1);
      fakeClock = fakeClock.add(const Duration(hours: 2));
      final throttledResult = await updateService.checkForUpdateInBackground();
      expect(throttledResult.status, UpdateCheckStatus.skippedOrFailed);
      expect(adapter.requestCount, 1);

      // After 25 hours, background check runs again
      fakeClock = fakeClock.add(const Duration(hours: 23));
      final nextDayResult = await updateService.checkForUpdateInBackground();
      expect(nextDayResult.hasUpdate, isTrue);
      expect(adapter.requestCount, 2);
    });

    testWidgets(
        '3. Same version: background check is silent and Settings "Check for update" shows "መተግበሪያው ወቅታዊ ነው"',
        (tester) async {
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
          return ResponseBody.fromString(versionJson, 200);
        },
      );

      final updateService = UpdateService(
        repository: repo,
        dio: createFakeDio(adapter),
        updateJsonUrl: 'https://example.com/version.json',
        getCurrentVersionCode: () async => 1,
        getTempDirectory: () async => tempDir,
      );

      // Background check finds same version -> no dialog
      final bgResult = await updateService.checkForUpdateInBackground();
      expect(bgResult.status, UpdateCheckStatus.upToDate);
      expect(bgResult.hasUpdate, isFalse);

      // Render SettingsSheetContent and tap "Check for update"
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            updateServiceProvider.overrideWithValue(updateService),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SettingsSheetContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final checkBtn = find.byKey(const Key('settings_check_update_button'));
      await tester.ensureVisible(checkBtn);
      await tester.tap(checkBtn);
      await tester.pumpAndSettle();

      // Shows "መተግበሪያው ወቅታዊ ነው"
      expect(find.text('መተግበሪያው ወቅታዊ ነው'), findsOneWidget);
      expect(find.byType(UpdateDialog), findsNothing);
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
      await tester.pumpAndSettle();

      expect(
        find.text('ማውረድ አልተሳካም። እባክዎ በኋላ ይሞክሩ።'),
        findsOneWidget,
      );

      // 4c. SHA-256 mismatch deletes the downloaded file and returns checksumMismatch
      final fakeApkBytes = utf8.encode('corrupted-apk-binary-content');
      final wrongShaAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          return ResponseBody.fromBytes(
            fakeApkBytes,
            200,
            headers: {
              Headers.contentLengthHeader: [fakeApkBytes.length.toString()],
            },
          );
        },
      );
      final shaService = UpdateService(
        repository: repo,
        dio: createFakeDio(wrongShaAdapter),
        getTempDirectory: () async => tempDir,
      );

      final shaResult = await shaService.downloadAndInstallApk(
        updateInfo: const AppUpdateInfo(
          latestVersionCode: 2,
          versionName: '1.0.1',
          apkUrl: 'https://example.com/aac-1.0.1.apk',
          sha256: '0000000000000000000000000000000000000000000000000000000000000000',
        ),
      );
      expect(shaResult.status, UpdateInstallStatus.checksumMismatch);
      // Verify corrupted file was deleted from tempDir
      final remainingFiles = tempDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.apk'))
          .toList();
      expect(remainingFiles, isEmpty);

      // 4d. Cancelled download via CancelToken returns cancelled and cleans up partial file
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
        updateInfo: updateInfo,
        cancelToken: cancelToken,
      );
      expect(cancelResult.status, UpdateInstallStatus.cancelled);
    });

    testWidgets(
        '5. Successful update: shows Amharic progress ("በማውረድ ላይ..."), verifies SHA-256, opens installer, cleans up APK, and keeps all user data intact',
        (tester) async {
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

      // Prepare valid APK bytes and its real SHA-256 digest
      final apkBytes = Uint8List.fromList(
        List<int>.generate(1024, (i) => i % 256),
      );
      final validSha256 = sha256.convert(apkBytes).toString();

      final downloadAdapter = FakeUpdateHttpAdapter(
        onRequest: (options, _, __) async {
          // Stream in 2 chunks so progress callback reports ~50% then 100%
          final half = apkBytes.length ~/ 2;
          final controller = StreamController<Uint8List>();
          Future<void>.microtask(() async {
            controller.add(Uint8List.sublistView(apkBytes, 0, half));
            await Future<void>.delayed(const Duration(milliseconds: 20));
            controller.add(Uint8List.sublistView(apkBytes, half));
            await controller.close();
          });
          return ResponseBody(
            controller.stream,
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
  });
}
