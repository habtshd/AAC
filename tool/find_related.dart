// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List;

  for (final cat in categories) {
    for (final it in (cat['items'] as List)) {
      if (it['related'] != null) {
        print('Item with related: ${it['slug']}');
        print(const JsonEncoder.withIndent('  ').convert(it));
        return;
      }
    }
  }
}

