// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final testMap = {
    'yes': 'yes',
    'no': 'no',
    'water': 'water',
    'drank': 'drink',
    'thank_you': 'thank you',
    'happy': 'happy',
    'injera': 'bread',
    'mother': 'mother',
  };

  for (final entry in testMap.entries) {
    final slug = entry.key;
    final term = entry.value;

    final searchUri = Uri.parse(
        'https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(term)}');
    final req = await client.getUrl(searchUri);
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      if (list.isNotEmpty) {
        final id = list.first['_id'];
        final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
        final imgReq = await client.getUrl(imgUri);
        final imgResp = await imgReq.close();
        if (imgResp.statusCode == 200) {
          final bytes = await imgResp.fold<List<int>>([], (p, e) => p..addAll(e));
          final file = File('tool/arasaac_$slug.png');
          await file.writeAsBytes(bytes);
          print('Downloaded $slug -> ARASAAC ID $id (${bytes.length} bytes)');
        }
      }
    }
  }
  client.close();
}

