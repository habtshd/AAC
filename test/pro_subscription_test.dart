import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/data/free_tier_limits.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/services/voice_pack_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'audio_validation_test.dart' show FakeAudioPlayer;

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/pro_subscription_page.dart';
import 'package:ethiopian_aac/ui/quick_add_dialogs.dart';
import 'package:ethiopian_aac/ui/shared_library_dialog.dart';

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
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      labelOm: 'Bishaan',
      labelTi: 'ማይ',
      position: 0,
    ),
  ];

  group('PRO Subscription System', () {
    test('Subscribe validates receipt, persists offline, and handles expiration',
        () async {
      var now = DateTime.utc(2026, 11, 1, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final service = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );

      expect(SubscriptionPlan.monthly.priceBirr, 499);
      expect(kProMonthlyPriceBirr, 499);

      // Fresh install starts Free
      final initial = await service.loadAndCheckSubscription();
      expect(initial.status, SubscriptionStatus.free);
      expect(initial.isPro, isFalse);

      // Invalid receipt rejected (never fakes subscription status)
      await expectLater(
        service.subscribe(
          phone: '0911223344',
          plan: SubscriptionPlan.monthly,
          paymentReference: '12',
        ),
        throwsA(isA<SubscriptionValidationException>()),
      );

      // Valid Monthly subscription activates for 30 days
      final active = await service.subscribe(
        phone: '0911223344',
        plan: SubscriptionPlan.monthly,
        paymentReference: 'TX-987654',
      );
      expect(active.status, SubscriptionStatus.active);
      expect(active.isPro, isTrue);
      expect(active.daysRemaining, 30);

      // Offline 10 days later: still active PRO
      backend.isAvailable = false;
      now = now.add(const Duration(days: 10));
      final offlineActive = await service.loadAndCheckSubscription();
      expect(offlineActive.isPro, isTrue);
      expect(offlineActive.daysRemaining, 20);

      // Clock-tampering backward does not extend expiration
      final tampered = await service.loadAndCheckSubscription(
        nowOverride: DateTime.utc(2026, 11, 2),
      );
      expect(tampered.daysRemaining, 20);

      // 31 days later: expired
      now = DateTime.utc(2026, 12, 2, 12, 0);
      final expired = await service.loadAndCheckSubscription();
      expect(expired.status, SubscriptionStatus.expired);
      expect(expired.isPro, isFalse);
      expect(expired.isExpired, isTrue);
    });

    test('Restore Purchase restores active Yearly PRO on a fresh device',
        () async {
      final now = DateTime.utc(2026, 11, 15, 10, 0);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      await backend.verifyAndActivatePurchase(
        phone: '0922334455',
        plan: SubscriptionPlan.yearly,
        paymentReference: 'YEARLY-5555',
      );

      final freshRepo = InMemoryRepository(testCategories, [], testItems);
      final service = SubscriptionService(
        freshRepo,
        backend: backend,
        clock: () => now,
      );

      final restored = await service.restorePurchase(phone: '0922334455');
      expect(restored, isNotNull);
      expect(restored!.isPro, isTrue);
      expect(restored.plan, SubscriptionPlan.yearly);
      expect(restored.daysRemaining, 365);

      // Unknown phone returns null
      expect(await service.restorePurchase(phone: '0900000001'), isNull);
    });

    test('1-Month Free PRO Trial grants 30 days once, expires, and cannot be re-claimed',
        () async {
      var now = DateTime.utc(2026, 11, 1, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final service = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );

      final trial = await service.startFreeTrial(phone: '0933445566');
      expect(trial.isPro, isTrue);
      expect(trial.isTrial, isTrue);
      expect(trial.hasUsedTrial, isTrue);
      expect(trial.daysRemaining, 30);

      // Second trial attempt rejected
      await expectLater(
        service.startFreeTrial(phone: '0933445566'),
        throwsA(isA<SubscriptionValidationException>()),
      );

      // After 31 days: trial expires
      now = DateTime.utc(2026, 12, 2, 12, 0);
      final expired = await service.loadAndCheckSubscription();
      expect(expired.isPro, isFalse);
      expect(expired.isExpired, isTrue);
      expect(expired.hasUsedTrial, isTrue);

      // Still cannot start another free trial after expiration
      await expectLater(
        service.startFreeTrial(phone: '0933445566'),
        throwsA(isA<SubscriptionValidationException>()),
      );
    });

    test('startFreeTrial falls back cleanly when legacy activate endpoint rejects online and copyWith keeps freeDaysLeft', () async {
      final now = DateTime.utc(2026, 11, 1, 12, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final dio = Dio(BaseOptions(baseUrl: 'https://aac.test'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/api/legacy/pro/restore') {
                handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {'record': null},
                  ),
                );
                return;
              }
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response<dynamic>(
                    requestOptions: options,
                    statusCode: 400,
                    data: {
                      'error':
                          'Payments are now confirmed by an administrator.',
                    },
                  ),
                ),
              );
            },
          ),
        );
      final service = SubscriptionService(
        repo,
        backend: WorkerSubscriptionBackend(baseUrl: 'https://aac.test', dio: dio),
        clock: () => now,
      );

      final trial = await service.startFreeTrial(phone: '0944556677');
      expect(trial.isPro, isTrue);
      expect(trial.isTrial, isTrue);
      expect(trial.hasUsedTrial, isTrue);

      const withFreeDays = SubscriptionState(freeDaysLeft: 14);
      expect(withFreeDays.copyWith(hasUsedTrial: true).freeDaysLeft, 14);
    });

    test('free days are counted from the server date and never grow back',
        () async {
      var now = DateTime.utc(2026, 11, 1);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final service = SubscriptionService(repo,
          backend: InMemorySubscriptionBackend(), clock: () => now);
      Map<String, dynamic> free() => {
            'plan': 'free',
            'server_now': now.millisecondsSinceEpoch,
            'free_ends_at':
                DateTime.utc(2026, 11, 11).millisecondsSinceEpoch,
          };

      final trial = await service.applyPlan(free());
      expect(trial.freeDaysLeft, 10);
      expect(trial.hasAllVoices, isTrue);
      FreeTierLimits.enabled = true;
      addTearDown(() {
        FreeTierLimits.enabled = false;
        FreeTierLimits.freeEnded = false;
      });
      FreeTierLimits.check('tile', 2, FreeTierLimits.maxCustomTiles);
      expect(() => FreeTierLimits.check('tile', 3, FreeTierLimits.maxCustomTiles),
          throwsA(isA<FreeTierLimitException>()));

      now = DateTime.utc(2026, 11, 12);
      final ended = await service.loadAndCheckSubscription();
      expect(ended.freeDaysLeft, 0);
      // The trial opened every language and voice; the free plan does not,
      // but it keeps the same few tiles.
      expect(ended.hasAllVoices, isFalse);
      FreeTierLimits.check('tile', 0, FreeTierLimits.maxCustomTiles);
      expect(() => FreeTierLimits.check('tile', 3, FreeTierLimits.maxCustomTiles),
          throwsA(isA<FreeTierLimitException>()));

      now = DateTime.utc(2026, 11, 2);
      expect((await service.loadAndCheckSubscription()).freeDaysLeft, 0);
    });

    testWidgets(
        'Free user keeps Amharic & English free, Oromo/Tigrigna gated until PRO subscribe',
        (tester) async {
      final now = DateTime.utc(2026, 11, 20, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final subService = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );
      final initialSub = await subService.loadAndCheckSubscription();

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          subscriptionServiceProvider.overrideWithValue(subService),
          initialSubscriptionProvider.overrideWithValue(initialSub),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CommunicatorSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Free users get Amharic only: English opens the PRO page without switching
      await tester.ensureVisible(find.byKey(const Key('settings_lang_en')));
      await tester.tap(find.byKey(const Key('settings_lang_en')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      expect(container.read(settingsProvider).resolvedLanguage, 'am');
      Navigator.of(tester.element(find.byType(ProSubscriptionPage))).pop();
      await tester.pumpAndSettle();

      // Tapping Afaan Oromoo while Free opens ProSubscriptionPage without switching
      await tester.ensureVisible(find.byKey(const Key('settings_lang_om')));
      await tester.tap(find.byKey(const Key('settings_lang_om')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      expect(find.byKey(const Key('pro_free_card')), findsOneWidget);
      expect(find.byKey(const Key('pro_paid_card')), findsOneWidget);
      expect(container.read(settingsProvider).resolvedLanguage, 'am');

      final proListScrollable = find.descendant(
        of: find.byKey(const Key('pro_page_list')),
        matching: find.byType(Scrollable),
      ).first;

      // Payment goes through Billing; no receipt box or trial button here.
      await tester.scrollUntilVisible(
        find.byKey(const Key('pro_open_billing_button')),
        150,
        scrollable: proListScrollable,
      );
      expect(find.byKey(const Key('pro_receipt_input')), findsNothing);

      // The server confirms the payment and the plan unlocks.
      await container.read(subscriptionProvider.notifier).applyPlan({
        'plan': 'pro',
        'cycle': 'monthly',
        'server_now': now.millisecondsSinceEpoch,
        'free_ends_at': now.millisecondsSinceEpoch,
        'paid_until':
            now.add(const Duration(days: 30)).millisecondsSinceEpoch,
      });
      await tester.pumpAndSettle();
      expect(container.read(subscriptionProvider).isPro, isTrue);

      // Navigate back to CommunicatorSettingsScreen and switch to Afaan Oromoo & Tigrigna
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings_lang_om')));
      await tester.tap(find.byKey(const Key('settings_lang_om')));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'om');

      await tester.ensureVisible(find.byKey(const Key('settings_lang_ti')));
      await tester.tap(find.byKey(const Key('settings_lang_ti')));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'ti');
    });

    test(
        'Test Voice (playVoiceSample) plays correct sample for every language (am, en, om, ti) and gender (female, male)',
        () async {
      final bundledSamples = <String>{
        'audio/am/hello.mp3',
        'audio/am/thank_you.mp3',
        'audio/am_male/hello_male.mp3',
        'audio/am_male/thank_you_male.mp3',
        'audio/en/hello.mp3',
        'audio/en/thank_you.mp3',
        'audio/en/hello_male.mp3',
        'audio/en/thank_you_male.mp3',
        'audio/om/hello.mp3',
        'audio/om/thank_you.mp3',
        'audio/om/hello_male.mp3',
        'audio/om/thank_you_male.mp3',
        'audio/ti/hello.mp3',
        'audio/ti/thank_you.mp3',
        'audio/ti/hello_male.mp3',
        'audio/ti/thank_you_male.mp3',
      };
      final player = FakeAudioPlayer();
      final audio = AudioService(
        player: player,
        assetRegistry: AssetRegistry(preloadedAssetPaths: bundledSamples),
        maleVoiceFetcher: (_, __) async => null,
      );
      addTearDown(audio.dispose);

      FreeTierLimits.voicesLocked = false;
      FreeTierLimits.proOnlyLocked = false;

      for (final lang in ['am', 'en', 'om', 'ti']) {
        for (final gender in ['female', 'male']) {
          player.playedSources.clear();
          final ok = await audio.playVoiceSample(
            languageOverride: lang,
            genderOverride: gender,
          );
          expect(ok, isTrue, reason: 'Failed for $lang / $gender');
          final expectedDir =
              (lang == 'am' && gender == 'male') ? 'audio/am_male' : 'audio/$lang';
          final suffix = gender == 'male' ? '_male.mp3' : '.mp3';
          expect(
            player.playedSources,
            ['$expectedDir/hello$suffix', '$expectedDir/thank_you$suffix'],
            reason: 'Wrong clips played for $lang / $gender',
          );
        }
      }
    });

    test(
        'Expired PRO subscription blocks already-downloaded voice packs and installed TTS (ድምፅ ጫን)',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final dir = Directory.systemTemp.createTempSync('aac_sub_packs_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
      var ttsCalls = 0;
      final fakeTts = _FakeTtsService(onSpeak: () {
        ttsCalls++;
        return true;
      });
      final player = FakeAudioPlayer();
      final audio = AudioService(
        player: player,
        ttsService: fakeTts,
        assetRegistry: AssetRegistry(preloadedAssetPaths: const {
          'audio/am/water.mp3',
        }),
        maleVoiceFetcher: (_, __) async => Uint8List.fromList([1, 2, 3]),
      );
      addTearDown(() async {
        FreeTierLimits.voicesLocked = false;
        FreeTierLimits.proOnlyLocked = false;
        await deleteVoicePack('om_female');
        await deleteVoicePack('am_male');
        audio.dispose();
      });

      // Simulate packs already downloaded while the user had active PRO.
      await storeVoicePackFile(
          'om_female', 'water.mp3', Uint8List.fromList([9, 9, 9]));
      await storeVoicePackFile(
          'am_male', 'water_male.mp3', Uint8List.fromList([8, 8, 8]));

      const waterItem = Item(
        id: 1,
        categoryId: 1,
        slug: 'home.water',
        labelAm: 'ውሃ',
        labelEn: 'Water',
        labelOm: 'Bishaan',
        labelTi: 'ማይ',
        audioPath: 'audio/am/water.mp3',
      );

      // Active PRO subscriber: downloaded Oromo pack & installed TTS work.
      FreeTierLimits.voicesLocked = false;
      FreeTierLimits.proOnlyLocked = false;
      audio
        ..language = 'om'
        ..voiceGender = 'female';
      expect(await audio.speak([waterItem]), isTrue);
      expect(await audio.speakTtsOnly('ሰላም', languageOverride: 'am'), isTrue);
      expect(ttsCalls, 1);

      // PRO subscription finishes: already-downloaded packs and installed TTS
      // are immediately blocked!
      FreeTierLimits.voicesLocked = true;
      FreeTierLimits.proOnlyLocked = true;

      player.playedSources.clear();
      // Oromo downloaded pack must NOT play when PRO is expired.
      expect(await audio.speak([waterItem]), isFalse);
      expect(player.playedSources, isEmpty);

      // Installed TTS (`ድምፅ ጫን`) must NOT speak when PRO is expired.
      expect(await audio.speakTtsOnly('ሰላም', languageOverride: 'am'), isFalse);
      expect(ttsCalls, 1);

      // Downloaded Amharic Male pack must NOT play; falls back to free Amharic Female.
      audio
        ..language = 'am'
        ..voiceGender = 'male';
      player.playedSources.clear();
      expect(await audio.speak([waterItem]), isTrue);
      expect(player.playedSources, ['audio/am/water.mp3']);
    });

    testWidgets(
        'Free plan user opening Shared Library is redirected to ProSubscriptionPage',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      FreeTierLimits.proOnlyLocked = true;
      addTearDown(() {
        FreeTierLimits.proOnlyLocked = false;
        FreeTierLimits.enabled = false;
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showSharedLibraryBrowserDialog(
                    context,
                    repository: repo,
                    language: 'am',
                    highContrast: false,
                  ),
                  child: const Text('Open Library'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Library'));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const Key('shared_library_browser_dialog')), findsNothing);
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      expect(find.text('Shared Community Library'), findsWidgets);
    });

    testWidgets(
        'Clicking PRO settings (Voice Packs / Voice Settings) or hitting Free add limits directs to ProSubscriptionPage',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final subService = SubscriptionService(
        repo,
        backend: InMemorySubscriptionBackend(isAvailable: false),
      );
      final initialSub = await subService.loadAndCheckSubscription();
      FreeTierLimits.enabled = true;
      FreeTierLimits.voicesLocked = true;
      FreeTierLimits.proOnlyLocked = true;
      addTearDown(() {
        FreeTierLimits.enabled = false;
        FreeTierLimits.voicesLocked = false;
        FreeTierLimits.proOnlyLocked = false;
      });

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          subscriptionServiceProvider.overrideWithValue(subService),
          initialSubscriptionProvider.overrideWithValue(initialSub),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CommunicatorSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Tapping Voice Packs on Free plan redirects to ProSubscriptionPage
      await tester.ensureVisible(find.byKey(const Key('settings_voice_packs')));
      await tester.tap(find.byKey(const Key('settings_voice_packs')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tapping Voice Settings on Free plan redirects to ProSubscriptionPage
      await tester.ensureVisible(find.byKey(const Key('settings_open_tts_btn')));
      await tester.tap(find.byKey(const Key('settings_open_tts_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Save 1 folder (maxFolders = 1), then showQuickAddFolderDialog redirects to ProSubscriptionPage
      await repo.saveFolder(const CommunicationFolder(
        nameAm: 'ማህደር',
        nameEn: 'Folder 1',
        createdAt: 0,
      ));
      showQuickAddFolderDialog(
        tester.element(find.byType(CommunicatorSettingsScreen)),
        repository: repo,
        registry: AssetRegistry(preloadedAssetPaths: const {}),
        language: 'am',
        highContrast: false,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick_add_folder_dialog')), findsNothing);
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
    });
  });
}

class _FakeTtsService implements TtsService {
  _FakeTtsService({required this.onSpeak});

  final bool Function() onSpeak;

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) => statusNotifier;

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback =
      ValueNotifier<String?>(null);

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async => onSpeak();

  @override
  Future<void> stop() async {}

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {}
}
