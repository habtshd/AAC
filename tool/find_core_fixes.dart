// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() async {
  final client = HttpClient();
  final testMap = {
    'what_22620': 22620,
    'what_22624': 22624,
    'who_9853': 9853,
    'who_9854': 9854,
    'yes_5584': 5584,
    'yes_5583': 5583,
    'yes_31973': 31973,
    'thumbs_up_search': null,
  };

  final dir = Directory('scratch/check_fixes');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  // Search thumbs up
  final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/thumbs%20up');
  final req = await client.getUrl(uri);
  final resp = await req.close();
  final body = await resp.transform(utf8.decoder).join();
  final list = jsonDecode(body) as List;
  print('thumbs up search results:');
  for (final it in list) {
    print('  ID ${it['_id']} | ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
  }

  // Also search for ok / okay / all right / thumb
  final uri2 = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/ok');
  final req2 = await client.getUrl(uri2);
  final resp2 = await req2.close();
  final body2 = await resp2.transform(utf8.decoder).join();
  final list2 = jsonDecode(body2) as List;
  print('ok search results:');
  for (final it in list2) {
    print('  ID ${it['_id']} | ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
  }

  // Also search for location / place pin / map
  final uri3 = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/map');
  final req3 = await client.getUrl(uri3);
  final resp3 = await req3.close();
  final body3 = await resp3.transform(utf8.decoder).join();
  final list3 = jsonDecode(body3) as List;
  print('map search results:');
  for (final it in list3.take(5)) {
    print('  ID ${it['_id']} | ${(it['keywords'] as List?)?.map((k)=>k['keyword']).take(3).toList()}');
  }

  client.close();
}

