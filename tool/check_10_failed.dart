// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final testMap = {
    'when': 13773,
    'where': 5283,
    'who': 18807,
    'no': 5285,
    'why': 7964,
    'earlier': 13773,
    'bad': 22152,
    'yesterday': 13773,
    'coffee': 2388,
    'genfo': 27850,
  };

  for (final entry in testMap.entries) {
    final slug = entry.key;
    final id = entry.value;
    print('\n=== $slug (ID $id) ===');
    // Check if ID exists in API
    final apiUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/$id');
    try {
      final req = await client.getUrl(apiUri);
      final resp = await req.close();
      print('API status: ${resp.statusCode}');
      if (resp.statusCode != 200) {
        // search alternative
        final sUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/${Uri.encodeComponent(slug)}');
        final sReq = await client.getUrl(sUri);
        final sResp = await sReq.close();
        final sBody = await sResp.transform(utf8.decoder).join();
        final sList = jsonDecode(sBody) as List;
        print('Search fallback for "$slug": ${sList.take(2).map((x) => x['_id']).toList()}');
      }
    } catch (e) {
      print('API error: $e');
    }

    // Check image download
    for (final size in [500, 300]) {
      final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_$size.png');
      try {
        final req = await client.getUrl(imgUri);
        final resp = await req.close();
        print('Static size $size: HTTP ${resp.statusCode}');
      } catch (e) {
        print('Static size $size error: $e');
      }
    }
  }
  client.close();
}

