// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final seedFile = File('assets/seed/vocabulary.json');
  final data = jsonDecode(seedFile.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  for (final cat in categories) {
    final catSlug = cat['slug'] as String;
    final catName = cat['name_en'] as String;
    print('\n=========================================');
    print('CATEGORY: $catName ($catSlug)');
    print('=========================================');
    final items = cat['items'] as List<dynamic>;
    for (final it in items) {
      final slug = it['slug'] as String;
      final am = it['am'] as String;
      final en = it['en'] as String;
      final f = File('assets/symbols/$slug.png');
      final size = f.existsSync() ? f.lengthSync() : -1;
      print('${slug.padRight(22)} | ${am.padRight(16)} | ${en.padRight(25)} | size=$size');
    }
  }
}

