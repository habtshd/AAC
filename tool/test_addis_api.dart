// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const apiKey = 'sk_931aa2d7-da3c-421d-93a0-039361612570_776a7a352cb66a6597866eeacdd8757204cf403c492af0286a347fdd308ef962';
  final client = HttpClient();

  try {
    print('Calling Addis AI generations API for test word...');
    final request = await client.postUrl(Uri.parse('https://api.addisassistant.com/api/v1/voice/generations'));
    request.headers.set('x-api-key', apiKey);
    request.headers.set('Content-Type', 'application/json; charset=utf-8');

    final payload = jsonEncode({
      'client_request_id': 'req_${DateTime.now().millisecondsSinceEpoch}',
      'voice_id': 'am-hamen',
      'language': 'am',
      'text': 'አዎ',
      'output_format': 'mp3_44100'
    });
    request.add(utf8.encode(payload));

    final response = await request.close();
    print('Status: ${response.statusCode}');
    print('Content-Type: ${response.headers.contentType}');
    if (response.headers.contentType?.mimeType.contains('json') == true) {
      final body = await response.transform(utf8.decoder).join();
      print('Response JSON: $body');
    } else {
      final bytes = await response.fold<List<int>>([], (p, e) => p..addAll(e));
      print('Received binary audio bytes: ${bytes.length}');
      File('assets/audio/am/test_yes.mp3').writeAsBytesSync(bytes);
      print('Saved test_yes.mp3!');
    }
  } catch (e) {
    print('Error: $e');
  } finally {
    client.close();
  }
}
