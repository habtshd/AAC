// ignore_for_file: avoid_print
import 'dart:io';

void main() async {
  final client = HttpClient();
  final fixes = {
    'toe': 26035, // human foot with toes
    'home': 2317, // standard house with red roof and door
    'hospital': 36210, // hospital building with red cross
    'market': 32942, // market stall with fresh produce
    'take_action': 10148, // hand taking/picking up an object
    'medicine': 8163, // medicine bottle with pills
    'mouse': 2546, // realistic cute mouse
    'pig': 2327, // real pig
    'leopard': 2942, // real leopard
  };

  for (final entry in fixes.entries) {
    final slug = entry.key;
    final id = entry.value;

    final imgUri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
    final req = await client.getUrl(imgUri);
    final resp = await req.close();
    if (resp.statusCode == 200) {
      final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
      final file = File('assets/symbols/$slug.png');
      await file.writeAsBytes(bytes);
      print('Fixed $slug.png -> ARASAAC ID $id (${bytes.length} bytes)');

      // Also copy to artifact dir for preview
      final artifactFile = File('C:\\Users\\habts\\.gemini\\antigravity\\brain\\afae89c4-8e3a-42bf-8a2f-45704d67b067\\fixed_$slug.png');
      await artifactFile.writeAsBytes(bytes);
    } else {
      print('Failed to download ID $id for $slug');
    }
  }
  client.close();
}

