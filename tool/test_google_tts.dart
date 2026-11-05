import 'dart:io';

void main() async {
  final samples = {
    'yes': 'አዎ',
    'thank_you': 'አመሰግናለሁ',
    'water': 'ውሃ',
  };

  final client = HttpClient();
  for (final entry in samples.entries) {
    final word = entry.value;
    final slug = entry.key;
    final encoded = Uri.encodeComponent(word);
    final uri = Uri.parse(
        'https://translate.google.com/translate_tts?ie=UTF-8&q=$encoded&tl=am&client=tw-ob');
    final req = await client.getUrl(uri);
    req.headers.set('User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36');
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
      final file = File('tool/sample_google_$slug.mp3');
      await file.writeAsBytes(bytes);
      print('SUCCESS! Wrote ${file.path} (${bytes.length} bytes for $word)');
    } else {
      print('Failed for $word: ${resp.statusCode}');
    }
  }
}
