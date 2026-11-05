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

  // Handle words like "my family" -> "family"
  if (text.startsWith('my ')) {
    text = text.substring(3).trim();
  }

  return text;
}

void main() async {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(await seedFile.readAsString()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final items = <String, String>{}; // rawSlug -> searchTerm
  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      final en = it['en'] as String?;
      items[slug] = getSearchTerm(slug, en);
    }
  }

  print('Total items to map: ${items.length}');
  print('First 20 mappings:');
  items.entries.take(20).forEach((e) => print('  ${e.key} -> "${e.value}"'));
}

