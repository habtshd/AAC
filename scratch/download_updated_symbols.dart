import 'dart:io';
import '../tool/verify_curation_coverage.dart';

const Set<String> updatedSlugs = {
  'open',
  'sleep',
  'today',
  'tomorrow',
  'soon',
  'gomen',
  'pasta',
  'scrambled_eggs',
  'potato',
  'rice',
  'meat',
  'pizza',
  'burger',
  'doro_wat',
  'tibs',
  'milk',
  'juice',
  'tea',
  'firfir',
  'kinche',
  'kolo',
  'apple',
  'egg',
  'kitfo',
  'ayib',
  'misir',
  'kik',
  'honey',
  'biscuit',
  'soup',
  'orange',
  'mango',
  'papaya',
  'soda',
  'are_you_fine',
  'how_are_you',
  'how_are_you_f',
  'excuse_me',
  'god_bless_you',
  'praise_god',
  'happy_holiday',
  'school',
  'park',
  'swimming_pool',
  'open_action',
  'head',
  'eye',
  'ear',
  'mouth',
  'teeth',
  'nose',
  'hair',
  'leg',
  'finger',
  'bandage',
  'face',
  'shoulder',
  'back_body',
  'tongue',
  'neck',
  'pain',
  'dog',
  'cat',
  'cow',
  'sheep',
  'chicken_animal',
  'bird',
  'horse',
  'donkey',
  'lion',
  'goat',
  'rabbit',
  'fish',
  'duck',
  'elephant',
  'monkey',
  'bee',
  'camel',
  'zebra',
  'giraffe',
  'frog',
  'butterfly',
  'snake',
  'turtle',
  'ant',
};

Future<void> main() async {
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 15);
  final queue = updatedSlugs.toList();
  var cursor = 0;
  int ok = 0;
  int fail = 0;

  Future<void> worker() async {
    while (true) {
      if (cursor >= queue.length) return;
      final slug = queue[cursor++];
      final id = curatedArasaacIds[slug]!;
      final targetFile = File('assets/symbols/$slug.png');
      bool downloaded = false;
      for (final size in [500, 300]) {
        try {
          final uri = Uri.parse(
              'https://static.arasaac.org/pictograms/$id/${id}_$size.png');
          final req = await client.getUrl(uri);
          final resp = await req.close();
          if (resp.statusCode == 200) {
            final bytes =
                await resp.fold<List<int>>([], (p, e) => p..addAll(e));
            if (bytes.length > 500) {
              await targetFile.writeAsBytes(bytes);
              downloaded = true;
              break;
            }
          }
        } catch (_) {}
      }
      if (downloaded) {
        ok++;
      } else {
        fail++;
        print('FAILED: $slug ($id)');
      }
    }
  }

  await Future.wait(List.generate(12, (_) => worker()));
  client.close(force: true);
  print('Downloaded $ok/${queue.length} updated symbols (failed: $fail)');
  exit(0);
}
