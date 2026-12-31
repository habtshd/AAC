import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/services/sentence_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TileRepository tiles;
  const builder = SentenceBuilder();

  setUpAll(() async {
    tiles = TileRepository(
        repository: await InMemoryRepository.loadFromSeed());
  });

  test('action words say "I did it", each once', () async {
    final labels = [
      for (final t in await tiles.getWordTilesForSubCategory('action'))
        t.labelAm!,
    ];
    expect(labels, contains('ተቀመጥኩ'));
    expect(labels.where((l) => l.startsWith('መ') && l != 'መጣሁ'), isEmpty);
    expect(labels.where((l) => l == 'በላሁ'), hasLength(1));
    expect(labels.toSet(), hasLength(labels.length));
  });

  test('the sentence is the word in Amharic; English keeps its recording',
      () async {
    final sit = (await tiles.getTileByKey('actions.sit'))!;
    expect(builder.build(sit, language: 'am').text, 'ተቀመጥኩ');
    final en = builder.build(sit, language: 'en');
    expect(en.text, 'I want to sit.');
    expect(en.bundledSentRelativePath, 'audio/en/sent_bd8d5202.mp3');
  });

  test('feelings text has no ይሰማኛል', () async {
    for (final t in await tiles.getSearchableTiles()) {
      if (t.communicatorCategory != 'feelings') continue;
      expect(builder.build(t, language: 'am').text, isNot(contains('ይሰማኛል')));
    }
  });

  test('sentences with "to sit" still show the sit picture', () async {
    final phrases = await tiles.getBundledPhraseTiles();
    final sit = phrases.firstWhere((t) => t.labelAm == 'መቀመጥ ወደድኩ');
    expect(sit.imagePath, contains('sit'));
  });
}
