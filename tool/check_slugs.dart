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
    'pharmacy', 'park', 'shop', 'restaurant', 'room', 'kitchen', 'bus_stop', 'library',
    'jump', 'sit', 'stand', 'sing', 'dance', 'cook', 'clean', 'wait_action',
    'nose', 'hair', 'arm', 'leg', 'finger', 'knee', 'bandage',
    'goat', 'rabbit', 'fish', 'duck', 'elephant', 'monkey', 'bee'
  ];
  var collisions = 0;
  for (final c in candidates) {
    if (allSlugs.contains(c)) {
      print('COLLISION: $c');
      collisions++;
    }
  }
  print('Checked ${candidates.length} candidates. Collisions: $collisions');
}
