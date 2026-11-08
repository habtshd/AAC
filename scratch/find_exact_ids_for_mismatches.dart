import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final queries = [
    'later',
    'after',
    'future',
    'steak',
    'beef',
    'cheese',
    'cereal',
    'nuts',
    'peanuts',
    'greeting',
    'greet',
  ];
  final client = HttpClient();
  for (final q in queries) {
    final req = await client.getUrl(Uri.parse(
        'https://api.arasaac.org/v1/pictograms/en/search/${Uri.encodeComponent(q)}'));
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 200) {
      final list = jsonDecode(body) as List<dynamic>;
      final top = list.take(3).map((m) {
        final kws = (m['keywords'] as List<dynamic>)
            .map((k) => k['keyword'])
            .join(', ');
        return '${m['_id']} ($kws)';
      }).join(' | ');
      print('$q -> $top');
    }
  }
  client.close(force: true);
  exit(0);
}
