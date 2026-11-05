// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  
  final words = ['give', 'receive', 'help', 'put', 'place', 'want', 'see', 'look', 'finish', 'wait'];

  for (final word in words) {
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(word)}');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final list = jsonDecode(body) as List<dynamic>;
    print('\n=======================================');
    print('SEARCH: "$word" (${list.length} results)');
    print('=======================================');
    for (final it in list) {
      final id = it['_id'];
      final kws = (it['keywords'] as List<dynamic>?)?.map((k) => k['keyword']).toList() ?? [];
      final cats = it['categories'] as List<dynamic>? ?? [];
      // print if it matches usual verbs or actions or person
      print('  ID $id | kws: $kws | cats: $cats');
    }
  }
  client.close();
}

