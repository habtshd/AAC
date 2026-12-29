import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/custom_word_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the one-line quick add saves.
CustomWordInput quickAdd(String text, String category) => CustomWordInput(
      labelAm: text,
      labelEn: text,
      labelOm: text,
      labelTi: text,
      sentenceOverrideAm: text,
      sentenceOverrideEn: text,
      sentenceOverrideOm: text,
      sentenceOverrideTi: text,
      communicatorCategory: category,
      templateType: 'response',
    );

ContextExpression said(String key, CommunicationIntention intention) =>
    ContextExpression(
      tileKey: key,
      intention: intention.key,
      textAm: 'x',
      isCustomOverride: true,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryRepository repo;
  late TileRepository tiles;

  setUp(() async {
    repo = await InMemoryRepository.loadFromSeed();
    tiles = TileRepository(repository: repo);
  });

  Future<List<String>> response() async =>
      (await tiles.getDirectTilesForIntention(CommunicationIntention.response))
          .map((t) => t.tileKey)
          .toList();
  Future<List<String>> greeting() async =>
      (await tiles.getDirectTilesForIntention(CommunicationIntention.greeting))
          .map((t) => t.tileKey)
          .toList();
  Future<List<String>> page(String slug) async =>
      (await tiles.getTilesForIntentionCategory(
              CommunicationIntention.request, slug))
          .map((t) => t.tileKey)
          .toList();
  Future<int> folder() => repo.saveFolder(const CommunicationFolder(
        nameAm: 'የእኔ',
        nameEn: 'Mine',
        createdAt: 0,
      ));

  for (final category in ['responses', kOwnPageCategory]) {
    test('a folder word saved as $category shows only in its folder', () async {
      final before = await response();
      final folderId = await folder();
      final key = 'custom:${await repo.saveCustomWord(quickAdd('ኳስ', category))}';
      await repo.addTileToFolder(folderId, key);

      expect(await response(), before);
      expect(await greeting(), isNot(contains(key)));
      expect(await page('objects'), isNot(contains(key)));
      expect((await tiles.getTilesForFolder(folderId)).map((t) => t.tileKey),
          [key]);

      // Fixing the word in one language must not bring it back.
      final id = int.parse(key.split(':').last);
      await repo.saveCustomWord(
        CustomWordInput(
          labelAm: 'ኳሶች',
          labelEn: 'ኳስ',
          labelOm: 'ኳስ',
          labelTi: 'ኳስ',
          sentenceOverrideAm: 'ኳሶች',
          sentenceOverrideEn: 'ኳስ',
          sentenceOverrideOm: 'ኳስ',
          sentenceOverrideTi: 'ኳስ',
          communicatorCategory: category,
          templateType: 'response',
        ),
        existingId: id,
      );
      expect(await response(), before);
      expect(await page('objects'), isNot(contains(key)));

      // With its folder gone it must still be reachable.
      await repo.deleteFolder(folderId);
      final somewhere = [...await response(), ...await page('objects')];
      expect(somewhere, contains(key));
    });

    test('a word saved as $category on a user-made page stays there', () async {
      final before = await response();
      final catId = await repo.saveCategory(const Category(
        id: 0,
        slug: 'toys_mine',
        nameAm: 'መጫወቻ',
        nameEn: 'Toys',
        color: 0xFF00838F,
        sortOrder: 99,
      ));
      final key = 'custom:${await repo.saveCustomWord(quickAdd('መኪና', category))}';
      await repo.setItemCategories(key, [catId]);
      await repo.saveContextExpression(said(key, CommunicationIntention.request));

      expect(await page('toys_mine'), [key]);
      expect(await response(), before);
      expect(await greeting(), isNot(contains(key)));
      expect(await page('objects'), isNot(contains(key)));
    });
  }

  test('words added on the Response page stay, even when also in a folder',
      () async {
    final folderId = await folder();
    final quick =
        'custom:${await repo.saveCustomWord(quickAdd('እሺ በቃ', 'responses'))}';
    await repo.saveContextExpression(said(quick, CommunicationIntention.response));
    final form = 'custom:${await repo.saveCustomWord(const CustomWordInput(
      labelAm: 'ምናልባት',
      labelEn: 'Maybe',
      communicatorCategory: 'responses',
      templateType: 'response',
    ))}';
    await repo.addTileToFolder(folderId, quick);
    await repo.addTileToFolder(folderId, form);
    expect(await response(), containsAll([quick, form]));
  });

  test('greetings show in Greeting; Response keeps only the ones that answer',
      () async {
    final inResponse = await response();
    final inGreeting = await greeting();
    expect(inResponse, hasLength(33));
    expect(inGreeting, hasLength(25));
    expect(inResponse.where((k) => k.startsWith('greetings.')), [
      'greetings.thank_you',
      'greetings.fine',
      'greetings.sorry',
      'greetings.please',
      'greetings.no_problem',
    ]);
    expect(inResponse, containsAll(['home.what', 'home.today']));
  });

  test('greetings leave Response on phones that reordered or hid them there',
      () async {
    await tiles.reorderCategoryTiles(
        'responses', ['greetings.hello', 'home.yes']);
    await tiles.setTileHidden('greetings.peace', true,
        categorySlug: 'responses');
    expect(await response(), hasLength(33));
    expect(await response(), isNot(contains('greetings.hello')));
    expect(await greeting(), contains('greetings.hello'));
    expect(await greeting(), isNot(contains('greetings.peace')));
  });

  testWidgets('+ Add Word inside a folder puts the word in that folder',
      (tester) async {
    late int folderId;
    late List<String> before;
    await tester.runAsync(() async {
      folderId = await folder();
      before = await response();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        tileRepositoryProvider.overrideWithValue(tiles),
      ],
      child: MaterialApp(
        home: CustomWordFormScreen(
          initialCategory: kOwnPageCategory,
          folderId: folderId,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byKey(const Key('custom_label_en')), 'Ball');
    await tester.tap(find.byKey(const Key('custom_word_save_button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(() async {
      final inFolder = await tiles.getTilesForFolder(folderId);
      expect(inFolder.single.labelEn, 'Ball');
      expect(await response(), before);
    });
  });
}
