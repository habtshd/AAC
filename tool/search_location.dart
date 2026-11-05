// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  for (final q in ['where is it', 'place', 'location', 'gps', 'address', 'marker', 'destination', 'compass']) {
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(q)}');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final list = jsonDecode(body) as List;
    print('\n=== $q (${list.length}) ===');
    for (var i = 0; i < list.length && i < 3; i++) {
      final it = list[i];
      print('  ID ${it['_id']} | ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()} | cats: ${it['categories']}');
    }
  }
  client.close();
}

