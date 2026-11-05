// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

const Map<String, String> customOverrides = {
  'injera': 'bread',
  'doro_wat': 'stew',
  'shiro': 'soup',
  'ayib': 'cheese',
  'tibs': 'meat',
  'dabo': 'bread',
  'wat': 'stew',
  'are_you_fine': 'how are you',
  'see_you_tomorrow': 'goodbye',
  'see_you': 'see you',
  'take_care': 'goodbye',
  'praise_god': 'pray',
  'all_core': 'all',
  'dont_like': 'dislike',
  'dont_understand': 'confused',
  'very_happy': 'happy',
  'close_action': 'close',
  'drink_action': 'drink',
  'eat_action': 'eat',
  'wait_action': 'wait',
  'take_action': 'take',
  'chicken_animal': 'chicken',
  'cook_person': 'cook',
  'cousin_uncle': 'cousin',
  'cousin_aunt': 'cousin',
  'back_body': 'back',
  'drank_verb': 'drink',
};

const Map<String, String> verbLemmas = {
  'drank': 'drink',
  'ate': 'eat',
  'went': 'go',
  'saw': 'see',
  'played': 'play',
  'placed': 'put',
  'stopped': 'stop',
  'received': 'receive',
  'helped': 'help',
  'gave': 'give',
  'came': 'come',
  'walked': 'walk',
  'sat': 'sit',
  'slept': 'sleep',
  'washed': 'wash',
  'waited': 'wait',
  'climbed': 'climb',
  'cooked': 'cook',
  'read': 'read',
  'wrote': 'write',
  'swam': 'swim',
  'danced': 'dance',
  'sang': 'sing',
  'listened': 'listen',
  'bought': 'buy',
  'called': 'call',
  'fell': 'fall',
  'finished': 'finish',
  'wanted': 'want',
  'liked': 'like',
  'opened': 'open',
  'closed': 'close',
  'stood': 'stand',
  'ran': 'run',
};

String getSearchTerm(String slug, String? en) {
  if (customOverrides.containsKey(slug)) {
    return customOverrides[slug]!;
  }

  var text = (en ?? slug).toLowerCase().trim();
  if (text.startsWith('i ')) {
    text = text.substring(2).trim();
  }

  if (verbLemmas.containsKey(text)) {
    return verbLemmas[text]!;
  }
  if (verbLemmas.containsKey(slug)) {
    return verbLemmas[slug]!;
  }

  if (text.startsWith('my ')) {
    text = text.substring(3).trim();
  }

  return text;
}

Future<int?> searchArasaac(HttpClient client, String term) async {
  try {
    final encoded = Uri.encodeComponent(term);
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/bestsearch/$encoded');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      if (list.isNotEmpty) {
        return (list.first as Map<String, dynamic>)['_id'] as int?;
      }
    }
  } catch (_) {}

  // Fallback to general search
  try {
    final encoded = Uri.encodeComponent(term);
    final uri = Uri.parse('https://api.arasaac.org/v1/pictograms/en/search/$encoded');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      if (list.isNotEmpty) {
        return (list.first as Map<String, dynamic>)['_id'] as int?;
      }
    }
  } catch (_) {}

  return null;
}

Future<bool> downloadImage(HttpClient client, int id, File targetFile) async {
  // Try 500px first for crisp high-resolution
  for (final size in [500, 300]) {
    try {
      final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_$size.png');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode == 200) {
        final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
        if (bytes.length > 500) {
          await targetFile.writeAsBytes(bytes);
          return true;
        }
      }
    } catch (_) {}
  }
  return false;
}

Future<void> main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(await seedFile.readAsString()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final items = <String, Map<String, dynamic>>{};
  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      items[slug] = it as Map<String, dynamic>;
    }
  }

  print('Starting ARASAAC modern pictogram download for ${items.length} vocabulary items...');

  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 10);

  var index = 0;
  var successCount = 0;
  var fallbackCount = 0;
  var failCount = 0;

  for (final entry in items.entries) {
    index++;
    final slug = entry.key;
    final item = entry.value;
    final en = item['en'] as String?;
    final targetFile = File('assets/symbols/$slug.png');

    final primaryTerm = getSearchTerm(slug, en);
    var id = await searchArasaac(client, primaryTerm);

    if (id == null && slug.contains('_')) {
      final altTerm = slug.replaceAll('_', ' ');
      id = await searchArasaac(client, altTerm);
    }

    if (id == null && en != null && en.isNotEmpty) {
      final firstWord = en.split(' ').first.toLowerCase();
      id = await searchArasaac(client, firstWord);
    }

    if (id != null) {
      final ok = await downloadImage(client, id, targetFile);
      if (ok) {
        successCount++;
        if (index % 15 == 0 || index == items.length) {
          print('[$index/${items.length}] Downloaded $slug.png from ARASAAC ID $id ("$primaryTerm")');
        }
      } else {
        failCount++;
        print('[$index/${items.length}] Failed image download for $slug (ID $id)');
      }
    } else {
      fallbackCount++;
      print('[$index/${items.length}] No ARASAAC ID found for "$slug" (term: "$primaryTerm")');
    }

    // Polite delay between API calls
    await Future.delayed(const Duration(milliseconds: 120));
  }

  client.close();

  print('=== ARASAAC Download Complete ===');
  print('Total items: ${items.length}');
  print('Success: $successCount');
  print('No ID found (retained existing): $fallbackCount');
  print('Failed downloads: $failCount');
}

