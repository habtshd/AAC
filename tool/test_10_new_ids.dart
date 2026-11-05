// ignore_for_file: avoid_print
import 'dart:io';

void main() async {
  final client = HttpClient();
  final testMap = {
    'when': 22621,
    'where': 7764,
    'who': 9080,
    'no': 5525,
    'why': 24763,
    'earlier': 13028,
    'bad': 4690,
    'yesterday': 6926,
    'coffee': 2296,
    'genfo': 34749,
  };

  for (final entry in testMap.entries) {
    final slug = entry.key;
    final id = entry.value;
    final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
    final req = await client.getUrl(imgUri);
    final resp = await req.close();
    print('$slug (ID $id): HTTP ${resp.statusCode}');
  }
  client.close();
}
