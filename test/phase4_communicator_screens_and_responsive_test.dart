import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/communicator_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedPaths = <String>[];
  final StreamController<void> _completeCtrl =
      StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateCtrl =
      StreamController<PlayerState>.broadcast();

  bool holdPlayback = false;
  Completer<void>? _holdCompleter;

  @override
  Stream<void> get onPlayerComplete => _completeCtrl.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateCtrl.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> stop() async {
    if (_holdCompleter != null && !_holdCompleter!.isCompleted) {
      _holdCompleter!.complete();
    }
    _stateCtrl.add(PlayerState.stopped);
  }

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    final path = switch (source) {
      AssetSource(:final path) => path,
      DeviceFileSource(:final path) => path,
      _ => source.toString(),
    };
    playedPaths.add(path);
    _stateCtrl.add(PlayerState.playing);

    if (holdPlayback) {
      _holdCompleter = Completer<void>();
      await _holdCompleter!.future;
    }

    scheduleMicrotask(() {
      if (!_stateCtrl.isClosed) {
        _stateCtrl.add(PlayerState.completed);
        _completeCtrl.add(null);
      }
    });
  }

  @override
  Future<void> dispose() async {
    await _completeCtrl.close();
    await _stateCtrl.close();
  }
}

class _TestTtsService implements TtsService {
  final List<(String lang, String text)> spoken = <(String, String)>[];

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback =
      ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> openTtsSettings() async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    isSpeaking.value = true;
    spoken.add((language, text));
    isSpeaking.value = false;
    return true;
  }

  @override
  Future<void> stop() async {
    isSpeaking.value = false;
  }

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryRepository seedRepo;
  late TileRepository sharedTileRepo;

  setUpAll(() async {
    seedRepo = await InMemoryRepository.loadFromSeed();
    sharedTileRepo = TileRepository(repository: seedRepo);
    await sharedTileRepo.preload();
  });

  Widget buildHarness({
    required _TestAudioPlayer player,
    required _TestTtsService tts,
    AppSettings settings = const AppSettings(
      language: 'en',
      gridColumns: 5,
      hasCompletedOnboarding: true,
    ),
    double textScale = 1.0,
    String? editPin,
    bool useAacApp = false,
  }) {
    final audioService = AudioService(
      ttsService: tts,
      player: player,
    )..language = settings.resolvedLanguage;

    return ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(seedRepo),
        tileRepositoryProvider.overrideWithValue(sharedTileRepo),
        initialSettingsProvider.overrideWithValue(settings),
        audioServiceProvider.overrideWithValue(audioService),
        ttsServiceProvider.overrideWithValue(tts),
        editPinProvider.overrideWith((ref) => editPin),
      ],
      child: useAacApp
          ? const AacApp()
          : MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
              home: const CommunicatorScreen(),
            ),
    );
  }

  Future<void> pumpLoaded(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));
  }

  void assertMinTouchTargets(
    WidgetTester tester, {
    required Size viewport,
    required String contextLabel,
  }) {
    final minTarget = viewport.shortestSide >= 600 ? 88.0 : 72.0;
    final minBarHeight = viewport.shortestSide >= 600 ? 60.0 : 54.0;

    final tileFinder = find.byType(CommunicatorTileCard);
    expect(tileFinder, findsWidgets, reason: 'No tiles on $contextLabel');
    for (final elem in tileFinder.evaluate()) {
      final box = elem.renderObject as RenderBox;
      if (!box.hasSize) continue;
      expect(
        box.size.width,
        greaterThanOrEqualTo(minTarget - 0.01),
        reason: 'Tile width too small on $contextLabel: ${box.size}',
      );
      expect(
        box.size.height,
        greaterThanOrEqualTo(minTarget - 0.01),
        reason: 'Tile height too small on $contextLabel: ${box.size}',
      );
    }

    for (final keyStr in const ['fixed_bar_yes', 'fixed_bar_no', 'fixed_bar_help']) {
      final barFinder = find.byKey(Key(keyStr));
      expect(barFinder, findsOneWidget, reason: 'Missing $keyStr on $contextLabel');
      final size = tester.getSize(barFinder);
      expect(
        size.width,
        greaterThanOrEqualTo(minTarget - 0.01),
        reason: '$keyStr width too small on $contextLabel: $size',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(minBarHeight - 0.01),
        reason: '$keyStr height too small on $contextLabel: $size',
      );
    }
  }

  group('Section 5B multi-size responsive matrix (1.0x and 1.5x text scale)', () {
    const sizes = <Size>[
      Size(360, 640),
      Size(412, 915),
      Size(915, 412),
      Size(768, 1024),
      Size(1024, 768),
      Size(1280, 800),
    ];

    for (final size in sizes) {
      for (final scale in const <double>[1.0, 1.5]) {
        testWidgets(
          'renders Home, Requests, and Category cleanly at ${size.width.toInt()}x${size.height.toInt()} (scale $scale)',
          (tester) async {
            final errors = <FlutterErrorDetails>[];
            final oldOnError = FlutterError.onError;
            FlutterError.onError = (details) {
              errors.add(details);
            };
            try {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1.0;
              addTearDown(tester.view.resetPhysicalSize);
              addTearDown(tester.view.resetDevicePixelRatio);

              final player = _TestAudioPlayer();
              final tts = _TestTtsService();
              addTearDown(player.dispose);
              addTearDown(tts.dispose);

              await tester.pumpWidget(
                buildHarness(
                  player: player,
                  tts: tts,
                  textScale: scale,
                ),
              );
              await pumpLoaded(tester);

              // 1. Home screen checks
              final ctxHome = '${size.width.toInt()}x${size.height.toInt()}@${scale}x Home';
              expect(errors, isEmpty, reason: 'Overflow/error on $ctxHome: $errors');
              expect(find.byType(Icon), findsNothing, reason: 'Icons forbidden on $ctxHome');
              expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
              expect(find.byKey(const Key('communicator_speak_button')), findsOneWidget);
              expect(find.byKey(const Key('communicator_yes_no_help_bar')), findsOneWidget);
              assertMinTouchTargets(tester, viewport: size, contextLabel: ctxHome);

              if (size.height < 420) {
                final gridRect = tester.getRect(find.byKey(const Key('communicator_home_grid')));
                final barRect = tester.getRect(find.byKey(const Key('communicator_yes_no_help_bar')));
                expect(
                  barRect.left,
                  greaterThanOrEqualTo(gridRect.right),
                  reason: 'Yes/No/Help bar should move to right side on phone landscape',
                );
              }
              if (size.width > 1200) {
                final shellRect = tester.getRect(find.byKey(const Key('communicator_centered_shell')));
                expect(shellRect.width, lessThanOrEqualTo(1200.01));
                expect(shellRect.left, greaterThan(20.0));
              }

              // 2. Navigate to Words -> Requests screen
              final wordsTile = find.byKey(const Key('home_tile_words'));
              await tester.ensureVisible(wordsTile);
              await tester.tap(wordsTile);
              await pumpLoaded(tester);

              final ctxWords = '${size.width.toInt()}x${size.height.toInt()}@${scale}x Words';
              expect(errors, isEmpty, reason: 'Overflow/error on $ctxWords: $errors');
              expect(find.byType(Icon), findsNothing, reason: 'Icons forbidden on $ctxWords');
              expect(find.byKey(const Key('communicator_words_grid')), findsOneWidget);
              assertMinTouchTargets(tester, viewport: size, contextLabel: ctxWords);

              final reqTile = find.byKey(const Key('words_tile_requests'));
              await tester.ensureVisible(reqTile);
              await tester.tap(reqTile);
              await pumpLoaded(tester);

              final ctxReq = '${size.width.toInt()}x${size.height.toInt()}@${scale}x Requests';
              expect(errors, isEmpty, reason: 'Overflow/error on $ctxReq: $errors');
              expect(find.byType(Icon), findsNothing, reason: 'Icons forbidden on $ctxReq');
              expect(find.byKey(const Key('communicator_requests_grid')), findsOneWidget);
              assertMinTouchTargets(tester, viewport: size, contextLabel: ctxReq);

              // 3. Navigate into Requests > Food category
              final foodTile = find.byKey(const Key('requests_tile_requests_food'));
              await tester.ensureVisible(foodTile);
              await tester.tap(foodTile);
              await pumpLoaded(tester);

              final ctxCat = '${size.width.toInt()}x${size.height.toInt()}@${scale}x Food';
              expect(errors, isEmpty, reason: 'Overflow/error on $ctxCat: $errors');
              expect(find.byType(Icon), findsNothing, reason: 'Icons forbidden on $ctxCat');
              expect(find.byKey(const Key('communicator_category_grid')), findsOneWidget);
              assertMinTouchTargets(tester, viewport: size, contextLabel: ctxCat);
            } finally {
              FlutterError.onError = oldOnError;
            }
          },
        );
      }
    }
  });

  group('Communicator behavior, Phone & Tablet orientations, and Settings PIN', () {
    testWidgets('phone portrait & landscape flow + preserves sentence on resize',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      await tester.pumpWidget(buildHarness(player: player, tts: tts));
      await pumpLoaded(tester);

      // Home has 9 sentence hubs + Words + Actions, Phrases, Favorites with real AAC symbol images
      expect(find.byKey(const Key('home_tile_sent_requests')), findsOneWidget);
      expect(find.byKey(const Key('home_tile_sent_questions')), findsOneWidget);
      expect(find.byKey(const Key('home_tile_words')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('home_tile_favorites')));
      expect(find.byKey(const Key('home_tile_favorites')), findsOneWidget);
      expect(find.byKey(const Key('placeholder_tile_home_sent_requests')), findsNothing);
      expect(find.byKey(const Key('placeholder_tile_home_phrases')), findsNothing);
      expect(find.byKey(const Key('placeholder_tile_home_favorites')), findsNothing);

      // Words -> Requests -> Toilet speaks on 1 tap
      await tester.ensureVisible(find.byKey(const Key('home_tile_words')));
      await tester.tap(find.byKey(const Key('home_tile_words')));
      await pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('words_tile_requests')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('one_tap_dot_requests_toilet')), findsOneWidget);
      expect(find.byKey(const Key('one_tap_dot_requests_food')), findsNothing);

      await tester.tap(find.byKey(const Key('requests_tile_requests_toilet')));
      await pumpLoaded(tester);
      expect(find.text('I want to go to the toilet.'), findsOneWidget);
      expect(player.playedPaths.last, 'audio/en/sent_069bbd8b.mp3');

      // Rotate / resize from phone portrait (412x915) to phone landscape (915x412)
      tester.view.physicalSize = const Size(915, 412);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('I want to go to the toilet.'), findsOneWidget);

      // Food category -> tap Injera builds & speaks "I want injera."
      await tester.tap(find.byKey(const Key('requests_tile_requests_food')));
      await pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_food.injera')));
      await pumpLoaded(tester);
      expect(find.text('I want injera.'), findsOneWidget);
      expect(player.playedPaths.last, 'audio/en/sent_e80fbfcd.mp3');

      // Back three times returns to Home while sentence remains
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('communicator_requests_grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('communicator_words_grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('communicator_home_grid')), findsOneWidget);
    });

    testWidgets('tablet landscape <-> portrait: Speak changes to Stop while speaking and Stop halts playback',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer()..holdPlayback = true;
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      await tester.pumpWidget(buildHarness(player: player, tts: tts));
      await pumpLoaded(tester);

      // Fixed bottom Yes button triggers speaking and switches Speak -> Stop
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Stop'), findsOneWidget);

      // Tapping Stop cancels active playback and restores Speak
      await tester.tap(find.byKey(const Key('communicator_speak_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Speak'), findsOneWidget);

      // Resize tablet to portrait (768x1024) keeping sentence intact
      tester.view.physicalSize = const Size(768, 1024);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('communicator_home_grid')), findsOneWidget);
    });

    testWidgets('touch hold delay (300ms) requires hold and Settings respects PIN lock',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      await tester.pumpWidget(
        buildHarness(
          player: player,
          tts: tts,
          settings: const AppSettings(
            language: 'en',
            touchDelayMs: 300,
            hasCompletedOnboarding: true,
          ),
          editPin: '1234',
        ),
      );
      await pumpLoaded(tester);

      // Quick tap (< 300ms) must not trigger fixed_bar_yes
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.playedPaths, isEmpty);

      // Hold for >= 320ms activates fixed_bar_yes
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('fixed_bar_yes'))),
      );
      await tester.pump(const Duration(milliseconds: 320));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(player.playedPaths, isNotEmpty);

      // Wrong PIN rejects Settings, valid PIN opens SettingsScreen
      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await pumpLoaded(tester);
      await tester.enterText(find.byKey(const Key('communicator_pin_field')), '0000');
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CommunicatorSettingsScreen), findsNothing);

      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await pumpLoaded(tester);
      await tester.enterText(find.byKey(const Key('communicator_pin_field')), '1234');
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CommunicatorSettingsScreen), findsOneWidget);
    });

    testWidgets('AacApp boots into CommunicatorScreen when registered & onboarded',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      await tester.pumpWidget(buildHarness(player: player, tts: tts, useAacApp: true));
      await pumpLoaded(tester);

      expect(find.byType(CommunicatorScreen), findsOneWidget);
      expect(find.byKey(const Key('communicator_home_grid')), findsOneWidget);
    });

    testWidgets('Words > Requests includes Animals & Objects while Words keeps Things, and sentence hub opens classified sentences',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      await tester.pumpWidget(buildHarness(player: player, tts: tts));
      await pumpLoaded(tester);

      // Open a sentence hub on Home -> Questions
      await tester.tap(find.byKey(const Key('home_tile_sent_questions')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('communicator_category_grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await pumpLoaded(tester);

      // Open Words -> Things is present, then open Requests -> Animals & Objects
      await tester.tap(find.byKey(const Key('home_tile_words')));
      await pumpLoaded(tester);
      expect(find.byKey(const Key('words_tile_things')), findsOneWidget);

      // Open Requests -> Animals & Objects folders appear without one-tap dots
      await tester.tap(find.byKey(const Key('words_tile_requests')));
      await pumpLoaded(tester);

      final animalsFolder = find.byKey(const Key('requests_tile_requests_animals'));
      final objectsFolder = find.byKey(const Key('requests_tile_requests_objects'));
      await tester.ensureVisible(animalsFolder);
      expect(animalsFolder, findsOneWidget);
      expect(find.byKey(const Key('one_tap_dot_requests_animals')), findsNothing);
      await tester.ensureVisible(objectsFolder);
      expect(objectsFolder, findsOneWidget);
      expect(find.byKey(const Key('one_tap_dot_requests_objects')), findsNothing);

      // Open Animals -> tap Dog builds & speaks "I want a dog."
      await tester.ensureVisible(animalsFolder);
      await tester.tap(animalsFolder);
      await pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_animals.dog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('item_tile_animals.dog')));
      await pumpLoaded(tester);
      expect(find.text('I want a dog.'), findsOneWidget);

      // Back to Requests -> open Objects -> Sweater tile is visible
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await pumpLoaded(tester);
      await tester.ensureVisible(objectsFolder);
      await tester.tap(objectsFolder);
      await pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_objects.sweater')), findsOneWidget);
    });
  });
}
