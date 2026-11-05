// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  print('Testing ARASAAC API...');
  final testWords = ['yes', 'no', 'water', 'drink', 'thank you'];

  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 10);

  for (final word in testWords) {
    try {
      final encoded = Uri.encodeComponent(word);
      final searchUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/$encoded');
      final req = await client.getUrl(searchUri);
      final resp = await req.close();

      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final jsonList = jsonDecode(body) as List<dynamic>;
        if (jsonList.isNotEmpty) {
          final first = jsonList.first as Map<String, dynamic>;
          final id = first['_id'];
          print('Found pictogram for "$word": ID $id');

          // Download sample image
          final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_300.png');
          final imgReq = await client.getUrl(imgUri);
          final imgResp = await imgReq.close();
          if (imgResp.statusCode == 200) {
            final bytes = await imgResp.fold<List<int>>([], (p, e) => p..addAll(e));
            final file = File('tool/sample_arasaac_$word.png');
            await file.writeAsBytes(bytes);
            print('  -> Downloaded ${file.path} (${bytes.length} bytes)');
          } else {
            print('  -> Failed image download: ${imgResp.statusCode}');
          }
        } else {
          print('No pictograms for "$word"');
        }
      } else {
        print('HTTP ${resp.statusCode} on search for "$word"');
      }
    } catch (e) {
      print('Error on "$word": $e');
    }
  }

  client.close();
}

