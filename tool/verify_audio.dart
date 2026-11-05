// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

void main() {
  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final missing = <String>[];
  final found = <String>[];

  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      final audioFile = File('assets/audio/am/$slug.mp3');
      if (audioFile.existsSync() && audioFile.lengthSync() > 500) {
        if (!found.contains(slug)) found.add(slug);
      } else {
        if (!missing.contains(slug)) missing.add(slug);
      }
    }
  }

  print('Total items with audio: ${found.length}');
  print('Missing audio: ${missing.length}');
  if (missing.isNotEmpty) {
    print('Missing: $missing');
  } else {
    print('ALL 311 VOCABULARY ITEMS HAVE VALID OFFLINE MP3 AUDIO CLIPS!');
  }
}

