// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final words = [
    'want', 'receive', 'give', 'help', 'put', 'see', 'go', 'come', 'play',
    'stopped', 'leave me alone', 'mouse', 'pig', 'leopard', 'house', 'hospital', 'market', 'toe', 'medicine', 'take'
  ];

  for (final word in words) {
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(word)}');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    if (resp.statusCode != 200) {
      print('=== Word: $word (Status: ${resp.statusCode}) ===');
      continue;
    }
    final body = await resp.transform(utf8.decoder).join();
    final list = jsonDecode(body) as List<dynamic>;
    print('=== Word: $word (Matches: ${list.length}) ===');
    for (var i = 0; i < list.length && i < 4; i++) {
      final item = list[i] as Map<String, dynamic>;
      final keywords = item['keywords'] as List<dynamic>?;
      final kwList = keywords?.map((k) => k['keyword']).take(5).toList() ?? [];
      print('  ID: ${item['_id']} | Keywords: $kwList | Categories: ${item['categories']}');
    }
  }
  client.close();
}
