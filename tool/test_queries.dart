// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  
  final queries = [
    'public park', 'green park', 'park with trees', 'bedroom', 'living room',
    'bank', 'post office', 'zoo', 'city', 'village', 'bridge',
    'to give', 'handing', 'give present', 'give apple',
    'receive gift', 'receive present', 'getting',
    'help person', 'helping', 'assist',
    'put down', 'place object',
    'want object', 'desire',
    'look at', 'watching',
    'finished', 'done',
    'dog', 'cat', 'cow', 'sheep', 'chicken', 'bird', 'horse', 'donkey', 'lion',
    'goat', 'rabbit', 'fish', 'duck', 'elephant', 'monkey', 'bee', 'camel',
    'zebra', 'giraffe', 'frog', 'butterfly', 'snake', 'turtle', 'ant'
  ];

  for (final q in queries) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(q)}');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) {
        // try search instead of bestsearch
        final uri2 = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(q)}');
        final req2 = await client.getUrl(uri2);
        final resp2 = await req2.close();
        if (resp2.statusCode != 200) {
          print('NOT_FOUND: $q');
          continue;
        }
        final body = await resp2.transform(utf8.decoder).join();
        final list = jsonDecode(body) as List<dynamic>;
        print('=== $q (search: ${list.length}) ===');
        for (var i = 0; i < list.length && i < 2; i++) {
          final it = list[i] as Map<String, dynamic>;
          print('  [${it['_id']}] ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
        }
        continue;
      }
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      print('=== $q (${list.length}) ===');
      for (var i = 0; i < list.length && i < 2; i++) {
        final it = list[i] as Map<String, dynamic>;
        print('  [${it['_id']}] ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
      }
    } catch (e) {
      print('ERR: $q -> $e');
    }
  }

  client.close();
}

