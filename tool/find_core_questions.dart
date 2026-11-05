// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  
  final terms = [
    'thumbs up', 'yes', 'affirmative',
    'thumbs down', 'negative',
    'what', 'question mark', 'question',
    'who', 'person', 'somebody',
    'where', 'location', 'place', 'map pin',
    'when', 'time',
    'why', 'how'
  ];

  for (final term in terms) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(term)}');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final list = jsonDecode(body) as List<dynamic>;
        print('\n=== TERM: "$term" (${list.length} results) ===');
        for (var i = 0; i < list.length && i < 4; i++) {
          final it = list[i] as Map<String, dynamic>;
          final id = it['_id'];
          final kws = (it['keywords'] as List?)?.map((k) => k['keyword']).take(4).toList();
          final cats = it['categories'];
          print('  ID $id | kws: $kws | cats: $cats');
        }
      }
    } catch (e) {
      print('ERR: $term -> $e');
    }
  }

  client.close();
}

