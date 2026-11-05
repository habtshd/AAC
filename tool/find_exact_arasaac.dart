// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final queries = [
    'house',
    'hospital',
    'market',
    'supermarket',
    'toes',
    'toe',
    'foot',
    'medicine',
    'pills',
    'take',
    'grab',
    'leopard',
    'pig',
    'mouse',
    'stomach',
    'chest',
    'knee',
    'elbow',
    'arm',
    'hand',
  ];

  for (final q in queries) {
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(q)}');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final list = jsonDecode(body) as List<dynamic>;
    print('=== Query: "$q" (Found ${list.length}) ===');
    for (var i = 0; i < list.length && i < 5; i++) {
      final item = list[i] as Map<String, dynamic>;
      final id = item['_id'];
      final kws = (item['keywords'] as List<dynamic>?)?.map((k) => k['keyword']).take(4).toList();
      final cats = item['categories'];
      print('  ID $id: keywords=$kws, categories=$cats');
    }
  }
  client.close();
}

