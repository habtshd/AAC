// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const apiKey = 'sk_931aa2d7-da3c-421d-93a0-039361612570_776a7a352cb66a6597866eeacdd8757204cf403c492af0286a347fdd308ef962';
  final client = HttpClient();

  final file = File('assets/seed/vocabulary.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final categories = data['categories'] as List<dynamic>;

  final itemsToGenerate = <String, String>{}; // slug -> Amharic text
  for (final cat in categories) {
    for (final it in (cat['items'] as List<dynamic>)) {
      final slug = it['slug'] as String;
      final am = it['am'] as String;
      itemsToGenerate[slug] = am;
    }
  }

  final outDir = Directory('assets/audio/am');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  print('Total distinct vocabulary items to process: ${itemsToGenerate.length}');

  var generated = 0;
  var skipped = 0;
  var failed = 0;
  var count = 0;
  final total = itemsToGenerate.length;

  for (final entry in itemsToGenerate.entries) {
    count++;
    final slug = entry.key;
    final am = entry.value;
    final outFile = File('${outDir.path}/$slug.mp3');

    // Skip if already generated and non-empty
    if (outFile.existsSync() && outFile.lengthSync() > 1000) {
      skipped++;
      continue;
    }

    var success = false;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final request = await client.postUrl(Uri.parse('https://api.addisassistant.com/api/v1/voice/generations'));
        request.headers.set('x-api-key', apiKey);
        request.headers.set('Content-Type', 'application/json; charset=utf-8');

        final payload = jsonEncode({
          'client_request_id': 'aac_${slug}_${DateTime.now().millisecondsSinceEpoch}',
          'voice_id': 'am-hamen',
          'language': 'am',
          'text': am,
          'output_format': 'mp3_44100'
        });
        request.add(utf8.encode(payload));

        final response = await request.close();
        if (response.statusCode == 200 || response.statusCode == 201) {
          final respJson = jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, dynamic>;
          final dataMap = respJson['data'] as Map<String, dynamic>;
          final audioUri = dataMap['audio'] as String;
          final base64Str = audioUri.substring(audioUri.indexOf(',') + 1);
          final audioBytes = base64Decode(base64Str);

          outFile.writeAsBytesSync(audioBytes);
          generated++;
          success = true;
          if (generated % 10 == 0 || count == total) {
            final creditsLeft = dataMap['usage']?['credits_remaining'];
            print('[$count/$total] Generated "$am" ($slug.mp3) - ${audioBytes.length} B | Credits left: $creditsLeft ETB');
          }
          break;
        } else {
          final errBody = await response.transform(utf8.decoder).join();
          print('  [Attempt $attempt] HTTP ${response.statusCode} for "$am" ($slug): $errBody');
          await Future<void>.delayed(const Duration(milliseconds: 1000));
        }
      } catch (e) {
        print('  [Attempt $attempt] Error for "$am" ($slug): $e');
        await Future<void>.delayed(const Duration(milliseconds: 1000));
      }
    }

    if (!success) {
      print('FAILED to generate "$am" ($slug)');
      failed++;
    }

    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  client.close();
  print('\n=== GENERATION SUMMARY ===');
  print('Total items: $total');
  print('Generated: $generated');
  print('Skipped (already existed): $skipped');
  print('Failed: $failed');
  print('All audio stored in: ${outDir.path}');
}

