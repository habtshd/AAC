// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const apiKey = 'sk_931aa2d7-da3c-421d-93a0-039361612570_776a7a352cb66a6597866eeacdd8757204cf403c492af0286a347fdd308ef962';
  final client = HttpClient();

  final testItems = [
    {'slug': 'yes', 'am': 'አዎ'},
    {'slug': 'no', 'am': 'አይ'},
    {'slug': 'water', 'am': 'ውሃ'},
    {'slug': 'want', 'am': 'እፈልጋለሁ'},
    {'slug': 'thank_you', 'am': 'አመሰግናለሁ'},
  ];

  final outDir = Directory('assets/audio/am');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  for (final it in testItems) {
    final slug = it['slug']!;
    final am = it['am']!;
    final outFile = File('${outDir.path}/$slug.mp3');

    print('Generating "$am" ($slug)...');
    final request = await client.postUrl(Uri.parse('https://api.addisassistant.com/api/v1/voice/generations'));
    request.headers.set('x-api-key', apiKey);
    request.headers.set('Content-Type', 'application/json; charset=utf-8');

    final payload = jsonEncode({
      'client_request_id': 'gen_${slug}_${DateTime.now().millisecondsSinceEpoch}',
      'voice_id': 'am-hamen',
      'language': 'am',
      'text': am,
      'output_format': 'mp3_44100'
    });
    request.add(utf8.encode(payload));

    final response = await request.close();
    if (response.statusCode != 200 && response.statusCode != 201) {
      final err = await response.transform(utf8.decoder).join();
      print('  Error (${response.statusCode}): $err');
      continue;
    }

    final respJson = jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, dynamic>;
    final data = respJson['data'] as Map<String, dynamic>;
    final audioUri = data['audio'] as String; // "data:audio/mpeg;base64,..."
    final base64Str = audioUri.substring(audioUri.indexOf(',') + 1);
    final audioBytes = base64Decode(base64Str);

    outFile.writeAsBytesSync(audioBytes);
    final creditsLeft = data['usage']?['credits_remaining'];
    print('  Saved ${outFile.path} (${audioBytes.length} bytes, credits left: $creditsLeft ETB)');
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  client.close();
  print('Test generation complete!');
}

