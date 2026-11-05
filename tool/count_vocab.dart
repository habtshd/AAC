// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final coreWords = <String>{};
  final allWords = <String>{};

  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final am = it['am'] as String;
      coreWords.add(am);
      allWords.add(am);
      if (it['has_related'] == true && it['related'] is List) {
        for (final r in it['related']) {
          allWords.add(r['am'] as String);
        }
      }
    }
  }

  print('Unique Core Words: ${coreWords.length}');
  print('Total Distinct Words (including related inflections): ${allWords.length}');
}
