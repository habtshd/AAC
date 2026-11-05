// ignore_for_file: avoid_print
import 'dart:io';

void main() async {
  final client = HttpClient();
  for (final size in [300, 500]) {
    final uri = Uri.parse('https://static.arasaac.org/pictograms/2248/2248_$size.png');
    final req = await client.getUrl(uri);
    final resp = await req.close();
    print('Size $size: status = ${resp.statusCode}, length = ${resp.contentLength}');
  }
  client.close();
}

