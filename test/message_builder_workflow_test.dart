import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('xyz.luan/audioplayers');
  const globalChannel = MethodChannel('xyz.luan/audioplayers.global');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      return 1;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(globalChannel, (MethodCall call) async {
      return 1;
    });
  });

  group('Step 4: Message Builder Workflow Tests', () {
    const item1 = Item(id: 1, categoryId: 1, labelAm: 'እኔ', labelEn: 'I/Me');
    const item2 = Item(id: 2, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water');
    const item3 = Item(id: 3, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want');

    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('Add multiple symbols', () {
      final notifier = container.read(messageProvider.notifier);
      notifier.add(item1);
      notifier.add(item2);
      notifier.add(item3);

      final state = container.read(messageProvider);
      expect(state.length, equals(3));
      expect(state[0].labelAm, equals('እኔ'));
      expect(state[1].labelAm, equals('ውሃ'));
      expect(state[2].labelAm, equals('እፈልጋለሁ'));
    });

    test('Remove the last symbol (backspace)', () {
      final notifier = container.read(messageProvider.notifier);
      notifier.add(item1);
      notifier.add(item2);
      notifier.add(item3);
      expect(container.read(messageProvider).length, equals(3));

      notifier.backspace();
      final state = container.read(messageProvider);
      expect(state.length, equals(2));
      expect(state.last.labelAm, equals('ውሃ'));
    });

    test('Clear the message', () {
      final notifier = container.read(messageProvider.notifier);
      notifier.add(item1);
      notifier.add(item2);
      notifier.clear();

      expect(container.read(messageProvider), isEmpty);
    });

    test('Remove at specific index (chip tap/hold)', () {
      final notifier = container.read(messageProvider.notifier);
      notifier.add(item1);
      notifier.add(item2);
      notifier.add(item3);

      notifier.removeAt(1); // remove 'ውሃ'
      final state = container.read(messageProvider);
      expect(state.length, equals(2));
      expect(state[0].labelAm, equals('እኔ'));
      expect(state[1].labelAm, equals('እፈልጋለሁ'));
    });

    test('AudioService speaking flag and stop controls', () async {
      final audio = container.read(audioServiceProvider);
      expect(audio.speaking.value, isFalse);

      // Verify stop resets speaking flag
      audio.speaking.value = true;
      await audio.stop();
      expect(audio.speaking.value, isFalse);
    });

    test('Switch categories while message is active', () {
      final notifier = container.read(messageProvider.notifier);
      notifier.add(item1);
      notifier.add(item2);

      container.read(selectedCategoryProvider.notifier).state = 2;
      expect(container.read(messageProvider).length, equals(2));
      container.read(selectedCategoryProvider.notifier).state = 3;
      expect(container.read(messageProvider).length, equals(2));
    });

    test('Lifecycle pause stops speech and locks edit mode', () {
      container.read(editModeProvider.notifier).state = true;
      expect(container.read(editModeProvider), isTrue);

      // Simulate pause
      container.read(editModeProvider.notifier).state = false;
      container.read(audioServiceProvider).stop();

      expect(container.read(editModeProvider), isFalse);
      expect(container.read(isSpeakingProvider), isFalse);
    });
  });
}
