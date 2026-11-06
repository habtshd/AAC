// ignore_for_file: avoid_print
import 'dart:io';

Future<void> main() async {
  final outDir = Directory('scratch/no_candidates');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  final client = HttpClient();
  final ids = [5525, 5526, 6144, 6155, 7179, 31859, 34341, 37825];

  for (final id in ids) {
    try {
      final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_300.png');
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode == 200) {
        final bytes = await resp.fold<List<int>>([], (p, e) => p..addAll(e));
        final f = File('${outDir.path}/arasaac_$id.png');
        await f.writeAsBytes(bytes);
        print('Downloaded ID $id -> ${f.path} (${bytes.length} bytes)');
      } else {
        print('Failed ID $id: ${resp.statusCode}');
      }
    } catch (e) {
      print('Error on $id: $e');
    }
  }
  client.close();
}
