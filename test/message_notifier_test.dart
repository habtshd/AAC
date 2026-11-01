import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';

void main() {
  const item1 = Item(id: 1, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water');
  const item2 = Item(id: 2, categoryId: 1, labelAm: 'ዳቦ', labelEn: 'Bread');
  const item3 = Item(id: 3, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want');

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  test('add adds items to the message list', () {
    final notifier = container.read(messageProvider.notifier);
    expect(container.read(messageProvider), isEmpty);

    notifier.add(item1);
    expect(container.read(messageProvider), [item1]);

    notifier.add(item2);
    expect(container.read(messageProvider), [item1, item2]);
  });

  test('backspace on an empty list does not throw and leaves list empty', () {
    final notifier = container.read(messageProvider.notifier);
    expect(container.read(messageProvider), isEmpty);

    notifier.backspace();
    expect(container.read(messageProvider), isEmpty);
  });

  test('clear empties the message list', () {
    final notifier = container.read(messageProvider.notifier);
    notifier.add(item1);
    notifier.add(item2);
    expect(container.read(messageProvider), hasLength(2));

    notifier.clear();
    expect(container.read(messageProvider), isEmpty);
  });

  test('removeAt with a valid index removes the item at that index', () {
    final notifier = container.read(messageProvider.notifier);
    notifier.add(item1);
    notifier.add(item2);
    notifier.add(item3);
    expect(container.read(messageProvider), [item1, item2, item3]);

    // Remove item at index 1 (item2)
    notifier.removeAt(1);
    expect(container.read(messageProvider), [item1, item3]);

    // Remove first item (item1 at index 0)
    notifier.removeAt(0);
    expect(container.read(messageProvider), [item3]);
  });

  test('removeAt with an invalid index ignores the call without error', () {
    final notifier = container.read(messageProvider.notifier);
    notifier.add(item1);
    notifier.add(item2);

    // Negative index
    notifier.removeAt(-1);
    expect(container.read(messageProvider), [item1, item2]);

    // Index equal to length
    notifier.removeAt(2);
    expect(container.read(messageProvider), [item1, item2]);

    // Index much greater than length
    notifier.removeAt(99);
    expect(container.read(messageProvider), [item1, item2]);
  });
}

