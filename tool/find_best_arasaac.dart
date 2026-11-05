// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  
  final testWords = [
    'give', 'receive', 'help', 'put', 'place', 'want', 'stop', 'finish',
    'more', 'like', 'dislike', 'again', 'now', 'all',
    'church', 'mosque', 'playground', 'restroom', 'pharmacy', 'park', 'shop', 'restaurant',
    'room', 'kitchen', 'bus stop', 'library', 'garden', 'stadium', 'airport', 'cinema', 'bank',
    'post office', 'swimming pool', 'zoo', 'village', 'city', 'bridge',
    'play', 'run', 'walk', 'wash', 'read', 'write', 'listen', 'draw', 'jump', 'sit', 'stand',
    'sing', 'dance', 'cook', 'clean', 'wait', 'eat', 'drink', 'swim', 'climb', 'push'
  ];

  for (final word in testWords) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(word)}');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) {
        print('NOT_FOUND: $word (Status: ${resp.statusCode})');
        continue;
      }
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      print('=== $word (${list.length} matches) ===');
      for (var i = 0; i < list.length && i < 3; i++) {
        final it = list[i] as Map<String, dynamic>;
        final id = it['_id'];
        final kws = (it['keywords'] as List<dynamic>?)?.map((k) => k['keyword']).take(4).toList();
        final cats = it['categories'];
        print('  [$id] kws=$kws | cats=$cats');
      }
    } catch (e) {
      print('ERROR: $word -> $e');
    }
  }

  client.close();
}

