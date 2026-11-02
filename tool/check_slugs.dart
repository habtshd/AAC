// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  final allSlugs = <String>{};
  for (final cat in categories) {
    for (final it in (cat['items'] as List)) {
      allSlugs.add(it['slug'] as String);
    }
  }

  final candidates = [
    // home (11)
    'again', 'stop', 'go', 'look_core', 'how', 'why', 'all_core', 'good', 'bad', 'now_core', 'help_me',
    // feelings (11)
    'surprised', 'proud', 'nervous', 'brave', 'confused', 'excited', 'embarrassed', 'lonely', 'tomorrow', 'tonight', 'soon',
    // food (11)
    'kitfo', 'ayib', 'misir', 'kik', 'honey', 'biscuit', 'soup', 'orange', 'mango', 'papaya', 'soda',
    // objects (11)
    'jacket', 'hat', 'scissors', 'ruler', 'clock', 'plate', 'fork', 'towel', 'comb', 'ball', 'car',
    // people (11)
    'boy', 'girl', 'man', 'woman', 'child', 'classmate', 'cook_person', 'farmer', 'guard', 'priest', 'sheikh',
    // greetings (11)
    'how_are_you', 'how_are_you_f', 'peace', 'take_care', 'excuse_me', 'no_problem', 'have_a_nice_day', 'see_you_tomorrow', 'god_bless_you', 'praise_god', 'happy_holiday',
    // places (11)
    'garden', 'stadium', 'airport', 'cinema', 'bank', 'post_office', 'swimming_pool', 'zoo', 'village', 'city', 'bridge',
    // actions (11)
    'eat_action', 'drink_action', 'help_action', 'look_action', 'give_action', 'take_action', 'open_action', 'close_action', 'swim', 'climb', 'push',
    // body (11)
    'face', 'shoulder', 'back_body', 'chest', 'toe', 'tongue', 'neck', 'elbow', 'fever', 'pain', 'injection',
    // animals (11)
    'camel', 'zebra', 'giraffe', 'frog', 'butterfly', 'snake', 'turtle', 'ant', 'mouse', 'pig', 'leopard'
  ];

  print('Testing ${candidates.length} candidates against existing ${allSlugs.length} slugs...');
  var collisions = 0;
  for (final c in candidates) {
    if (allSlugs.contains(c)) {
      print('COLLISION: $c');
      collisions++;
    }
  }
  print('Collisions found: $collisions');
}
