import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

const trustedClientToken = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
const winEpoch = 11644473600;

String generateSecMsGec() {
  final nowSeconds = DateTime.now().toUtc().millisecondsSinceEpoch / 1000.0;
  var ticks = nowSeconds + winEpoch;
  ticks -= ticks % 300;
  ticks *= 1e7;
  final strToHash = '${ticks.toStringAsFixed(0)}$trustedClientToken';
  final bytes = ascii.encode(strToHash);
  final digest = sha256.convert(bytes);
  return digest.toString().toUpperCase();
}

void main() async {
  print('Testing Edge TTS for Amharic with Sec-MS-GEC...');
  try {
    final bytes = await synthesizeEdgeTts(
      text: 'አዎ',
      voice: 'am-ET-MekdesNeural',
    );
    final file = File('tool/sample_yes_mekdes.mp3');
    await file.writeAsBytes(bytes);
    print('SUCCESS! Generated ${file.path} (${bytes.length} bytes)');

    final bytes2 = await synthesizeEdgeTts(
      text: 'አመሰግናለሁ',
      voice: 'am-ET-MekdesNeural',
    );
    final file2 = File('tool/sample_thank_you_mekdes.mp3');
    await file2.writeAsBytes(bytes2);
    print('SUCCESS! Generated ${file2.path} (${bytes2.length} bytes)');
  } catch (e, st) {
    print('Error: $e\n$st');
  }
}

Future<Uint8List> synthesizeEdgeTts({
  required String text,
  String voice = 'am-ET-MekdesNeural',
}) async {
  final connectionId = _generateHex(32);
  final secMsGec = generateSecMsGec();
  final url =
      'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1'
      '?TrustedClientToken=$trustedClientToken'
      '&Sec-MS-GEC=$secMsGec'
      '&Sec-MS-GEC-Version=1-130.0.2849.68'
      '&ConnectionId=$connectionId';

  final ws = await WebSocket.connect(
    url,
    headers: {
      'Pragma': 'no-cache',
      'Cache-Control': 'no-cache',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 Edg/130.0.0.0',
      'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
      'Accept-Encoding': 'gzip, deflate, br',
      'Accept-Language': 'en-US,en;q=0.9',
    },
  );

  final completer = Completer<Uint8List>();
  final audioChunks = <int>[];

  ws.listen(
    (data) {
      if (data is String) {
        if (data.contains('turn.end')) {
          ws.close();
          completer.complete(Uint8List.fromList(audioChunks));
        }
      } else if (data is List<int>) {
        if (data.length > 2) {
          final headerLen = (data[0] << 8) | data[1];
          if (data.length > 2 + headerLen) {
            final audioBytes = data.sublist(2 + headerLen);
            audioChunks.addAll(audioBytes);
          }
        }
      }
    },
    onError: (err) {
      if (!completer.isCompleted) completer.completeError(err);
    },
    onDone: () {
      if (!completer.isCompleted) {
        completer.complete(Uint8List.fromList(audioChunks));
      }
    },
  );

  final configMessage =
      'Content-Type:application/json; charset=utf-8\r\n'
      'Path:speech.config\r\n\r\n'
      '{"context":{"synthesis":{"audio":{"metadataoptions":{"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"},"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}';
  ws.add(configMessage);

  final requestId = _generateHex(32);
  final timestamp = DateTime.now().toUtc().toIso8601String();

  final ssml =
      '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="am-ET">'
      '<voice name="$voice">'
      '$text'
      '</voice>'
      '</speak>';

  final ssmlMessage =
      'X-RequestId:$requestId\r\n'
      'Content-Type:application/ssml+xml\r\n'
      'X-Timestamp:$timestamp\r\n'
      'Path:ssml\r\n\r\n'
      '$ssml';

  ws.add(ssmlMessage);

  return completer.future.timeout(const Duration(seconds: 15));
}

String _generateHex(int length) {
  const chars = '0123456789abcdef';
  final now = DateTime.now().microsecondsSinceEpoch.toString();
  final buf = StringBuffer();
  for (var i = 0; i < length; i++) {
    buf.write(chars[(i + now.hashCode) % chars.length]);
  }
  return buf.toString();
}
