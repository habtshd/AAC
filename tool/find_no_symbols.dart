// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  final queries = ['thumbs down', 'thumb down', 'no', 'dislike'];
  for (final q in queries) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(q)}');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List;
      print('=== QUERY: "$q" (Found ${list.length}) ===');
      for (final it in list.take(6)) {
        final kws = (it['keywords'] as List).map((k) => k['keyword']).take(4).toList();
        print('  ID ${it['_id']}: $kws');
      }
    } catch (e) {
      print('Error on $q: $e');
    }
  }
  client.close();
}
