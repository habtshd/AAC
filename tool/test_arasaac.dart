import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final words = ['apple', 'drink', 'water', 'happy', 'house'];

  for (final word in words) {
    try {
      final uri = Uri.parse('https://api.arasaac.org/api/pictograms/en/search/$word');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final list = jsonDecode(body) as List;
        if (list.isNotEmpty) {
          final first = list.first;
          final id = first['_id'];
          final keywords = (first['keywords'] as List?)?.map((k) => k['keyword']).take(3).toList();
          print('Found $word -> ID: $id, keywords: $keywords');

          // Download 500px PNG
          final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
          final imgReq = await client.getUrl(imgUri);
          final imgResp = await imgReq.close();
          if (imgResp.statusCode == 200) {
            final bytes = await imgResp.fold<List<int>>([], (p, e) => p..addAll(e));
            final file = File('tool/sample_$word.png');
            await file.writeAsBytes(bytes);
            print('Downloaded sample_$word.png (${bytes.length} bytes)');
          }
        } else {
          print('No results for $word');
        }
      } else {
        print('HTTP error ${resp.statusCode} for $word');
      }
    } catch (e) {
      print('Error for $word: $e');
    }
  }
  client.close();
}
