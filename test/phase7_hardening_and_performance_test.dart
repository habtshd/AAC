import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/prediction_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Mock Audioplayers platform channels for testing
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

  group('Phase 7: Hardening, Performance Benchmarks, and Offline Integrity', () {
    test('1. Security & Manifest Integrity: Cleartext disabled, no CAMERA, valid label and audio permission', () async {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(manifestFile.existsSync(), isTrue, reason: 'AndroidManifest.xml must exist');

      final content = await manifestFile.readAsString();
      expect(content.contains('android:usesCleartextTraffic="false"'), isTrue,
          reason: 'Cleartext traffic must be disabled');
      expect(content.contains('android.permission.CAMERA'), isFalse,
          reason: 'CAMERA permission must not be requested');
      expect(content.contains('android.permission.RECORD_AUDIO'), isTrue,
          reason: 'RECORD_AUDIO permission for caregiver custom audio');
      final hasDirectLabel = content.contains('Ethio AAC');
      final hasStringResource = content.contains('@string/app_name');
      expect(hasDirectLabel || hasStringResource, isTrue,
          reason: 'Launcher label must be set to Amharic AAC directly or via @string/app_name');
      if (hasStringResource) {
        final stringsFile = File('android/app/src/main/res/values/strings.xml');
        expect(stringsFile.existsSync(), isTrue);
        final stringsContent = await stringsFile.readAsString();
        expect(stringsContent.contains('Ethio AAC'), isTrue);
      }
    });

    test('2. Seed Vocabulary Integrity: Zero cloud/remote URLs and valid Amharic text', () async {
      final seedFile = File('assets/seed/vocabulary.json');
      expect(seedFile.existsSync(), isTrue);

      final content = await seedFile.readAsString();
      expect(content.contains('http://'), isFalse, reason: 'No remote HTTP endpoints in seed');
      expect(content.contains('https://'), isFalse, reason: 'No remote HTTPS endpoints in seed');

      final data = jsonDecode(content) as Map<String, dynamic>;
      final categories = data['categories'] as List;
      expect(categories.length, greaterThanOrEqualTo(6), reason: 'All 6 core categories must exist');

      var totalItems = 0;
      for (final cat in categories) {
        final items = cat['items'] as List;
        totalItems += items.length;
        for (final item in items) {
          final am = item['am'] as String?;
          expect(am != null && am.trim().isNotEmpty, isTrue, reason: 'Every item must have an Amharic label');
        }
      }
      expect(totalItems, greaterThanOrEqualTo(100), reason: 'Full vocabulary seed must exceed 100 tiles');
    });

    test('3. Search Latency Benchmark: 100 incremental search queries execute in < 50ms each', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final allItems = await repo.allItems();

      final searchTerms = ['ውሃ', 'አዎ', 'አይ', 'ምን', 'የት', 'ማን', 'መቼ', 'ጠጣሁ', 'እፈልጋለሁ', 'ደስ አለኝ'];
      final latencies = <int>[];

      for (int i = 0; i < 100; i++) {
        final term = searchTerms[i % searchTerms.length];
        final sw = Stopwatch()..start();
        final filtered = allItems.where((it) {
          final query = term.toLowerCase();
          return it.labelAm.toLowerCase().contains(query) ||
              (it.labelEn != null && it.labelEn!.toLowerCase().contains(query));
        }).toList();
        sw.stop();
        latencies.add(sw.elapsedMicroseconds);
        expect(filtered.isNotEmpty, isTrue);
      }

      final avgLatencyMicros = latencies.reduce((a, b) => a + b) / latencies.length;
      final maxLatencyMicros = latencies.reduce((a, b) => a > b ? a : b);
      final avgMs = avgLatencyMicros / 1000.0;
      final maxMs = maxLatencyMicros / 1000.0;

      // ignore: avoid_print
      print('=== SEARCH BENCHMARK: Avg=${avgMs.toStringAsFixed(3)}ms, Max=${maxMs.toStringAsFixed(3)}ms ===');
      expect(maxMs, lessThan(50.0), reason: 'Search response must be strictly < 50ms');
    });

    test('4. Next-Word Prediction Latency Benchmark: Collocation query executes in < 5ms', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final allItems = await repo.allItems();
      final waterItem = allItems.firstWhere((it) => it.labelAm == 'ውሃ');

      final sw = Stopwatch()..start();
      for (int i = 0; i < 100; i++) {
        final predictions = PredictionService.predictNext(
          currentMessage: [waterItem],
          allAvailableItems: allItems,
          limit: 4,
        );
        expect(predictions.any((it) => it.labelAm == 'እፈልጋለሁ' || it.labelAm == 'ጠጣሁ'), isTrue);
      }
      sw.stop();

      final totalMs = sw.elapsedMilliseconds;
      final avgPerQuery = totalMs / 100.0;

      // ignore: avoid_print
      print('=== PREDICTION BENCHMARK: 100 queries took ${totalMs}ms (Avg=${avgPerQuery.toStringAsFixed(3)}ms/query) ===');
      expect(avgPerQuery, lessThan(5.0), reason: 'Prediction must be practically instantaneous (< 5ms)');
    });

    test('5. Audio Latency & Interrupt Benchmark: Stop audio executes in < 50ms', () async {
      final audioService = AudioService();
      addTearDown(audioService.dispose);

      final items = [
        const Item(id: 1, categoryId: 1, labelAm: 'እርዳኝ!', audioPath: 'audio/am/help.mp3'),
      ];

      final playFuture = audioService.speak(items);
      expect(audioService.speaking.value, isTrue);

      final sw = Stopwatch()..start();
      await audioService.stop();
      sw.stop();

      expect(audioService.speaking.value, isFalse);
      await playFuture;

      // ignore: avoid_print
      print('=== AUDIO STOP LATENCY: ${sw.elapsedMilliseconds}ms ===');
      expect(sw.elapsedMilliseconds, lessThan(50), reason: 'Sound interruption must execute in < 50ms');
    });
  });
}
