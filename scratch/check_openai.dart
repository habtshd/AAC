import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const apiKey = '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';
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.parse('https://api.openai.com/v1/models'));
    req.headers.set('Authorization', 'Bearer $apiKey');
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    print('Status: ${resp.statusCode}');
    if (resp.statusCode == 200) {
      final data = jsonDecode(body) as Map<String, dynamic>;
      final models = (data['data'] as List).map((e) => e['id'] as String).toList()..sort();
      for (final m in models) {
        print(m);
      }
    } else {
      print(body);
    }
  } catch (e) {
    print('Error: $e');
  } finally {
    client.close();
  }
}

