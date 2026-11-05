// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final client = HttpClient();
  
  // Search for "where"
  final wUri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/where');
  final wReq = await client.getUrl(wUri);
  final wResp = await wReq.close();
  final wBody = await wResp.transform(utf8.decoder).join();
  final wList = jsonDecode(wBody) as List;
  print('where search results:');
  for (final it in wList) {
    print('  ID ${it['_id']} | ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
  }

  final ids = [5584, 5583, 5397, 31410, 22620, 22624, 9853, 9854, 7764, 11603];
  final dir = Directory('scratch/check_fixes');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  for (final id in ids) {
    final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
      await File('${dir.path}/$id.png').writeAsBytes(bytes);
      print('Downloaded $id.png (${bytes.length} bytes)');
    } else {
      print('Failed $id: ${resp.statusCode}');
    }
  }

  client.close();
}

