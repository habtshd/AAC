import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/conversations_service.dart';
import 'package:ethiopian_aac/ui/conversations_page.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConversationAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedSources = [];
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
    if (source is AssetSource) {
      playedSources.add(source.path);
    }
    _stateController.add(PlayerState.playing);
    scheduleMicrotask(() {
      if (!_completeController.isClosed) {
        _stateController.add(PlayerState.completed);
        _completeController.add(null);
      }
    });
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('xyz.luan/audioplayers');
  const globalChannel = MethodChannel('xyz.luan/audioplayers.global');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => 1);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(globalChannel, (MethodCall call) async => 1);
  });

  test('conversations.json covers all 9 non-home categories and 100% of their words',
      () {
    final vocabJson = jsonDecode(
      File('assets/seed/vocabulary.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final convJson = jsonDecode(
      File('assets/seed/conversations.json').readAsStringSync(),
    ) as Map<String, dynamic>;

    final vocabCats = <String, Set<String>>{};
    for (final c in vocabJson['categories'] as List<dynamic>) {
      final cat = c as Map<String, dynamic>;
      final slug = cat['slug'] as String;
      if (slug == 'home') continue;
      vocabCats[slug] = {
        for (final it in cat['items'] as List<dynamic>)
          (it as Map<String, dynamic>)['slug'] as String,
      };
    }

    final stories = (convJson['conversations'] as List<dynamic>)
        .map((e) => ConversationStory.fromJson(e as Map<String, dynamic>))
        .toList();

    expect(stories.length, 9);
    expect(
      stories.map((s) => s.categorySlug).toSet(),
      equals(vocabCats.keys.toSet()),
    );

    for (final story in stories) {
      final expectedSlugs = vocabCats[story.categorySlug]!;
      final covered = <String>{
        for (final turn in story.turns) ...turn.highlightSlugs,
      };
      expect(covered, equals(expectedSlugs),
          reason:
              'Category ${story.categorySlug} must cover 100% of its vocabulary words');
      expect(story.wordCount, equals(expectedSlugs.length));
      expect(story.turns.any((t) => t.isMom), isTrue);
      expect(story.turns.any((t) => !t.isMom), isTrue);
      for (var i = 1; i < story.turns.length; i++) {
        expect(story.turns[i].speaker, isNot(equals(story.turns[i - 1].speaker)),
            reason: '${story.categorySlug} turn $i must alternate speaker');
      }
      for (var i = 0; i < story.turns.length; i++) {
        final audioAm = story.turns[i].audioAm;
        expect(audioAm, isNotNull,
            reason: '${story.id} turn $i must define audio_am');
        expect(audioAm!, startsWith('audio/am/conv_'));
        expect(audioAm, endsWith('.mp3'));
        final file = File('assets/$audioAm');
        expect(file.existsSync(), isTrue,
            reason: 'Missing bundled audio file assets/$audioAm');
        expect(file.lengthSync(), greaterThan(1500),
            reason: 'Invalid/empty bundled audio file assets/$audioAm');
      }
    }
  });

  testWidgets('MessageBar dot menu includes Conversations and navigates cleanly',
      (tester) async {
    final convJson = jsonDecode(
      File('assets/seed/conversations.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final stories = (convJson['conversations'] as List<dynamic>)
        .map((e) => ConversationStory.fromJson(e as Map<String, dynamic>))
        .toList();
    const testItems = [
      Item(
        id: 1,
        categoryId: 2,
        labelAm: 'ደስ አለኝ',
        labelEn: 'I am happy',
        slug: 'feelings.happy',
        symbolPath: 'symbols/happy.png',
      ),
      Item(
        id: 2,
        categoryId: 2,
        labelAm: 'ደከመኝ',
        labelEn: 'Tired',
        slug: 'feelings.tired',
        symbolPath: 'symbols/tired.png',
      ),
      Item(
        id: 3,
        categoryId: 2,
        labelAm: 'ብርድ ተሰማኝ',
        labelEn: 'Cold',
        slug: 'feelings.cold',
        symbolPath: 'symbols/cold.png',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allItemsProvider.overrideWith((ref) => testItems),
          categoriesProvider.overrideWith((ref) => [
                const Category(
                  id: 1,
                  slug: 'home',
                  nameAm: 'መነሻ ገጽ',
                  nameEn: 'Home',
                  color: 0xFF0288D1,
                  sortOrder: 0,
                ),
              ]),
          initialSettingsProvider.overrideWithValue(const AppSettings()),
          conversationsProvider.overrideWith((ref) => stories),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: MessageBar(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open the ⋮ dot menu
    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();

    expect(find.text('ውይይቶች (Conversations)'), findsOneWidget);
    await tester.tap(find.text('ውይይቶች (Conversations)'));
    await tester.pumpAndSettle();

    expect(find.byType(ConversationsPage), findsOneWidget);
    expect(find.textContaining('ከእናቴ ጋር ስለ ስሜቶቼ'), findsOneWidget);

    // Open the Feelings story
    await tester.tap(find.textContaining('ከእናቴ ጋር ስለ ስሜቶቼ'));
    await tester.pumpAndSettle();

    // Step-by-step shows Mom's greeting and child's first reply with highlighted word chips
    expect(find.textContaining('ደህና አደርክ'), findsOneWidget);
    expect(find.text('ደከመኝ'), findsOneWidget);
    expect(find.text('ብርድ ተሰማኝ'), findsOneWidget);

    // Toggle full story view and scroll down to the ending turn
    await tester.tap(find.text('ሙሉ ታሪክ'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('ደህና እደሪ'),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('ደህና እደሪ'), findsOneWidget);
  });

  testWidgets('Tapping a conversation turn plays its bundled Amharic audio clip',
      (tester) async {
    final stories =
        await tester.runAsync(() => ConversationsService.loadConversations());
    expect(stories, isNotNull);
    final fakePlayer = _FakeConversationAudioPlayer();
    final audioService = AudioService(player: fakePlayer);
    addTearDown(audioService.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allItemsProvider.overrideWith((ref) => const <Item>[]),
          initialSettingsProvider.overrideWithValue(const AppSettings()),
          conversationsProvider.overrideWith((ref) => stories!),
          audioServiceProvider.overrideWithValue(audioService),
        ],
        child: const MaterialApp(
          home: ConversationsPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    await tester.tap(find.textContaining('ከእናቴ ጋር ስለ ስሜቶቼ'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('ደህና አደርክ'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    expect(
      fakePlayer.playedSources,
      contains('audio/am/conv_feelings_mom_t00.mp3'),
    );
  });
}
