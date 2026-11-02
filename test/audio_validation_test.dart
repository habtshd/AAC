import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/services/audio_service.dart';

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

  group('Step 5: Offline Amharic Audio Validation Tests', () {
    late AudioService audioService;

    setUp(() {
      audioService = AudioService();
    });

    tearDown(() {
      audioService.dispose();
    });

    test('1 & 3: Missing audio files skip gracefully without crashing or hanging', () async {
      const itemWithMissingAudio = Item(
        id: 1,
        categoryId: 1,
        labelAm: 'ውሃ',
        labelEn: 'Water',
        audioPath: 'audio/am/needs.water.mp3',
      );

      // Should complete quickly and gracefully without error
      await audioService.speak([itemWithMissingAudio], gapMs: 10);
      expect(audioService.speaking.value, isFalse);
    });

    test('4: Repeated speak calls cancel previous generation and do not overlap', () async {
      const item = Item(
        id: 2,
        categoryId: 1,
        labelAm: 'ዳቦ',
        labelEn: 'Bread',
        audioPath: 'audio/am/eat.bread.mp3',
      );

      // First call
      final future1 = audioService.speak([item, item], gapMs: 50);
      expect(audioService.speaking.value, isTrue);

      // Second call immediately overrides first
      final future2 = audioService.speak([item], gapMs: 10);
      expect(audioService.speaking.value, isTrue);

      await Future.wait([future1, future2]);
      expect(audioService.speaking.value, isFalse);
    });

    test('5: Stop interrupts playback reliably', () async {
      const item = Item(
        id: 3,
        categoryId: 1,
        labelAm: 'እፈልጋለሁ',
        audioPath: 'audio/am/core.want.mp3',
      );

      final future = audioService.speak([item, item, item], gapMs: 100);
      expect(audioService.speaking.value, isTrue);

      await audioService.stop();
      expect(audioService.speaking.value, isFalse);

      await future;
      expect(audioService.speaking.value, isFalse);
    });

    test('6 & 7: hasClip checks local device file and asset availability', () async {
      const itemWithoutAudio = Item(id: 4, categoryId: 1, labelAm: 'ሙከራ');
      expect(await audioService.hasClip(itemWithoutAudio), isFalse);

      const itemMissingAsset = Item(
        id: 5,
        categoryId: 1,
        labelAm: 'ሙከራ2',
        audioPath: 'audio/am/missing.mp3',
      );
      expect(await audioService.hasClip(itemMissingAsset), isFalse);

      // Create a temporary file to simulate a user custom recorded clip
      final tempDir = Directory.systemTemp.createTempSync('aac_test_');
      final tempAudioFile = File('${tempDir.path}/custom_rec.m4a')..writeAsStringSync('dummy audio');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final itemWithCustomAudio = Item(
        id: 6,
        categoryId: 1,
        labelAm: 'የተቀረጸ',
        audioPath: tempAudioFile.path,
        isCustom: true,
      );

      expect(await audioService.hasClip(itemWithCustomAudio), isTrue);
    });
  });
}

