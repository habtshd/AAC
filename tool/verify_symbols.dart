// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  final missing = <String>[];
  final found = <String>[];

  for (final cat in categories) {
    for (final it in (cat['items'] as List)) {
      final slug = it['slug'] as String;
      final png = File('assets/symbols/$slug.png');
      if (png.existsSync()) {
        if (!found.contains(slug)) found.add(slug);
      } else {
        if (!missing.contains(slug)) missing.add(slug);
      }
    }
  }

  print('Found symbols: ${found.length}');
  print('Missing symbols: ${missing.length}');
  if (missing.isNotEmpty) {
    print('Missing: $missing');
  } else {
    print('ALL VOCABULARY ITEMS HAVE CORRESPONDING PNG IMAGES!');
  }
}
