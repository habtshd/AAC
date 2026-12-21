import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/caregiver_dashboard_screen.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedSources = <String>[];
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setAudioContext(AudioContext ctx) async {}

  @override
  Future<void> stop() async {
    _stateController.add(PlayerState.stopped);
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
    playedSources.add(path);
    _stateController.add(PlayerState.playing);
    scheduleMicrotask(() {
      _stateController.add(PlayerState.completed);
      _completeController.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }
}

class _RecordingTtsService implements TtsService {
  final List<String> spokenTexts = <String>[];

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _omNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _tiNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) => switch (language) {
        'en' => englishStatusNotifier,
        'om' => _omNotifier,
        'ti' => _tiNotifier,
        _ => statusNotifier,
      };

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spokenTexts.add(text);
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    _omNotifier.dispose();
    _tiNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

Future<void> _pumpLoaded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump(const Duration(milliseconds: 250));
}

Widget _buildApp({
  required Repository repo,
  required TileRepository tileRepo,
  AppSettings settings = const AppSettings(language: 'am'),
  String? editPin,
  _RecordingAudioPlayer? playerOut,
  _RecordingTtsService? ttsOut,
}) {
  final player = playerOut ?? _RecordingAudioPlayer();
  final tts = ttsOut ?? _RecordingTtsService();
  final registry = AssetRegistry(
    preloadedAssetPaths: const <String>{
      'symbols/phone.png',
      'symbols/water.png',
      'symbols/hello.png',
      'symbols/yes.png',
      'symbols/all_core.png',
      'audio/am/hello.mp3',
      'audio/am/yes.mp3',
      'audio/am/water.mp3',
      'audio/am/phone.mp3',
    },
  );
  final audio = AudioService(
    player: player,
    ttsService: tts,
    assetRegistry: registry,
  )..language = settings.resolvedLanguage;
  final speech = CommunicatorSpeechService(audioService: audio)
    ..language = settings.resolvedLanguage;

  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      tileRepositoryProvider.overrideWithValue(tileRepo),
      initialSettingsProvider.overrideWithValue(settings),
      editPinProvider.overrideWith((ref) => editPin),
      assetRegistryProvider.overrideWithValue(registry),
      ttsServiceProvider.overrideWithValue(tts),
      audioServiceProvider.overrideWithValue(audio),
      communicatorSpeechServiceProvider.overrideWithValue(speech),
    ],
    child: const MaterialApp(
      home: CommunicatorScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 11: Full End-to-End Integration & Regression Suite', () {
    testWidgets('1. All 5 communication journeys, reusable item, message controls, navigation retention & unavailable state', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      final player = _RecordingAudioPlayer();
      final tts = _RecordingTtsService();

      await tester.pumpWidget(
        _buildApp(repo: repo, tileRepo: tileRepo, playerOut: player, ttsOut: tts),
      );
      await _pumpLoaded(tester);

      // Child Mode hides Caregiver controls
      expect(find.byKey(const Key('communicator_edit_mode_bar')), findsNothing);
      expect(find.byKey(const Key('edit_bar_caregiver_dashboard')), findsNothing);

      // Journey 1: Greeting
      await tester.tap(find.byKey(const Key('hub_tile_greeting')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_greetings.hello')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _pumpLoaded(tester);

      String barText() => tester
          .widget<TextField>(find.byKey(const Key('communicator_search_field')))
          .controller!
          .text;

      final afterGreeting = barText();
      expect(afterGreeting, isNotEmpty);

      // Back to Main Hub preserves message
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      expect(barText(), afterGreeting);

      // Journey 2: Response
      await tester.tap(find.byKey(const Key('hub_tile_response')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_home.yes')), findsOneWidget);
      await tester.tap(find.byKey(const Key('item_tile_home.yes')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _pumpLoaded(tester);
      final afterResponse = barText();
      expect(afterResponse, isNotEmpty);
      expect(afterResponse, isNot(afterGreeting));

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Journey 3: Request (food.water -> 'ውሃ እፈልጋለሁ')
      await tester.tap(find.byKey(const Key('hub_tile_request')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('request_subhub_want')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_food')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_food.water')));
      await _pumpLoaded(tester);
      final afterRequest = barText();
      expect(afterRequest, 'ውሃ እፈልጋለሁ');

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Journey 4: Question (reusable objects.phone)
      await tester.tap(find.byKey(const Key('hub_tile_question')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_objects.phone')));
      await _pumpLoaded(tester);
      final afterQuestion = barText();
      expect(afterQuestion, isNotEmpty);
      expect(afterQuestion, isNot(afterRequest));

      // Journey 5: Preference (reusable objects.phone + unavailable feelings item)
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('hub_tile_preference')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_objects.phone')));
      await _pumpLoaded(tester);
      final afterPreference = barText();
      expect(afterPreference, isNotEmpty);
      expect(afterPreference, isNot(afterQuestion));

      // Unavailable preference tiles are omitted from grid & keep message intact
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_feelings')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_feelings.happy')), findsNothing);
      expect(barText(), afterPreference);

      // Speak full message -> audio/TTS triggered
      await tester.tap(find.byKey(const Key('communicator_speak_button')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await _pumpLoaded(tester);
      expect(
        player.playedSources.isNotEmpty || tts.spokenTexts.isNotEmpty,
        isTrue,
      );

      // Delete Last removes the single token
      await tester.tap(find.byKey(const Key('communicator_delete_button')));
      await _pumpLoaded(tester);
      expect(barText(), isEmpty);

      // Select again and Clear resets entire message bar
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_objects.phone')));
      await _pumpLoaded(tester);
      expect(barText(), afterPreference);
      await tester.tap(find.byKey(const Key('communicator_clear_button')));
      await _pumpLoaded(tester);
      expect(barText(), isEmpty);
    });

    testWidgets('2. Child <-> Caregiver roundtrip preserves assets, persists edits, and keeps offline integrity', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(
        _buildApp(repo: repo, tileRepo: tileRepo, editPin: '2468'),
      );
      await _pumpLoaded(tester);

      // PIN gate opens Caregiver Settings -> Caregiver Dashboard -> Item editor
      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await _pumpLoaded(tester);
      await tester.enterText(find.byType(TextField).last, '2468');
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await _pumpLoaded(tester);

      await tester.ensureVisible(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await tester.tap(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await _pumpLoaded(tester);
      expect(find.byType(CaregiverDashboardScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('caregiver_card_items')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_mgmt_add_btn')));
      await _pumpLoaded(tester);
      await tester.enterText(
        find.byKey(const Key('item_editor_am_field')),
        'መጽሐፍ',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_editor_cat_objects')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('item_editor_cat_objects')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_editor_save_btn')));
      await _pumpLoaded(tester);

      // Return to Child Mode via Preview Child Mode & verify saved item appears
      await tester.tap(find.byTooltip('Back').last);
      await _pumpLoaded(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('caregiver_card_preview_child')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('caregiver_card_preview_child')));
      await _pumpLoaded(tester);

      expect(find.byKey(const Key('communicator_edit_mode_bar')), findsNothing);
      await tester.tap(find.byKey(const Key('communicator_open_search_btn')));
      await _pumpLoaded(tester);
      await tester.enterText(find.byKey(const Key('offline_search_input')), 'መጽሐፍ');
      await _pumpLoaded(tester);
      expect(find.text('መጽሐፍ'), findsWidgets);

      // Bundled physical assets remain intact on disk
      expect(File('assets/symbols/phone.png').existsSync(), isTrue);
      expect(File('assets/seed/vocabulary.json').existsSync(), isTrue);
    });
  });
}
