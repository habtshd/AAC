import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/services/audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('All 316 vocabulary items have verified playable audio clips', () async {
    final repo = await InMemoryRepository.loadFromSeed();
    final allItems = await repo.allItems();
    final audioService = AudioService();
    addTearDown(audioService.dispose);

    var hasClipCount = 0;
    final missingList = <String>[];

    for (final it in allItems) {
      final ok = await audioService.hasClip(it);
      if (ok) {
        hasClipCount++;
      } else {
        missingList.add('${it.slug} (${it.labelAm}) -> audioPath: ${it.audioPath}');
      }
    }

    print('Tested ${allItems.length} items: $hasClipCount HAS CLIP, ${missingList.length} MISSING');
    if (missingList.isNotEmpty) {
      print('Missing items:');
      for (final m in missingList) {
        print('  $m');
      }
    }

    expect(hasClipCount, equals(allItems.length));
  });
}
