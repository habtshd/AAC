// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The 10 sample core AAC words/phrases extracted from assets/seed/vocabulary.json
class AudioItem {
  final String labelAm;
  final String labelEn;
  final String phonetic;
  final List<String> fileNames;

  const AudioItem({
    required this.labelAm,
    required this.labelEn,
    required this.phonetic,
    required this.fileNames,
  });
}

const List<AudioItem> sampleItems = [
  AudioItem(
    labelAm: 'እርዳኝ!',
    labelEn: 'Help!',
    phonetic: 'Irdagn!',
    fileNames: ['help.mp3', 'help.wav', 'emergency_help.mp3', 'emergency_help.wav'],
  ),
  AudioItem(
    labelAm: 'አመመኝ',
    labelEn: "I'm in pain",
    phonetic: 'Amemegn',
    fileNames: ['pain.mp3', 'pain.wav'],
  ),
  AudioItem(
    labelAm: 'አዎ',
    labelEn: 'Yes',
    phonetic: 'Awo',
    fileNames: ['home.yes.mp3', 'home.yes.wav', 'resp_yes.mp3', 'resp_yes.wav'],
  ),
  AudioItem(
    labelAm: 'አይ',
    labelEn: 'No',
    phonetic: 'Ay',
    fileNames: ['home.no.mp3', 'home.no.wav', 'resp_no.mp3', 'resp_no.wav'],
  ),
  AudioItem(
    labelAm: 'ውሃ',
    labelEn: 'Water',
    phonetic: 'Wuha',
    fileNames: ['home.water.mp3', 'home.water.wav'],
  ),
  AudioItem(
    labelAm: 'እፈልጋለሁ',
    labelEn: 'I want',
    phonetic: 'Efeligalehu',
    fileNames: ['home.want.mp3', 'home.want.wav'],
  ),
  AudioItem(
    labelAm: 'እመሰግናለሁ',
    labelEn: 'Thank you',
    phonetic: 'Emeseginalehu',
    fileNames: ['home.thank_you.mp3', 'home.thank_you.wav'],
  ),
  AudioItem(
    labelAm: 'ምን',
    labelEn: 'What',
    phonetic: 'Min',
    fileNames: ['home.what.mp3', 'home.what.wav'],
  ),
  AudioItem(
    labelAm: 'ደስ አለኝ',
    labelEn: 'I am happy',
    phonetic: 'Des alegn',
    fileNames: ['feelings.happy.mp3', 'feelings.happy.wav'],
  ),
  AudioItem(
    labelAm: 'እንጀራ',
    labelEn: 'Injera',
    phonetic: 'Injera',
    fileNames: ['food.injera.mp3', 'food.injera.wav'],
  ),
];

Uint8List createWavHeader(int pcmDataLength, {int sampleRate = 24000, int channels = 1, int bitsPerSample = 16}) {
  final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final totalDataLen = pcmDataLength + 36;

  final header = Uint8List(44);
  final b = ByteData.sublistView(header);

  header.setRange(0, 4, ascii.encode('RIFF'));
  b.setUint32(4, totalDataLen, Endian.little);
  header.setRange(8, 12, ascii.encode('WAVE'));

  header.setRange(12, 16, ascii.encode('fmt '));
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, channels, Endian.little);
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, byteRate, Endian.little);
  b.setUint16(32, blockAlign, Endian.little);
  b.setUint16(34, bitsPerSample, Endian.little);

  header.setRange(36, 40, ascii.encode('data'));
  b.setUint32(40, pcmDataLength, Endian.little);

  return header;
}

Future<void> main(List<String> args) async {
  print('=== Google Gemini Speech Synthesis for Ethiopian AAC ===\n');

  String? apiKey;
  for (final arg in args) {
    if (arg.startsWith('--api-key=')) {
      apiKey = arg.substring('--api-key='.length).trim();
    }
  }
  apiKey ??= Platform.environment['GEMINI_API_KEY']?.trim();
  apiKey ??= Platform.environment['GOOGLE_API_KEY']?.trim();

  if (apiKey == null || apiKey.isEmpty) {
    print('ERROR: Missing Gemini API Key.\n');
    print('Usage: dart run tool/generate_gemini_audio.dart --api-key="YOUR_FREE_GEMINI_KEY"');
    exit(1);
  }

  final outputDir = Directory('assets/audio/am');
  if (!outputDir.existsSync()) {
    outputDir.createSync(recursive: true);
  }

  // Consistent, clear, natural prebuilt voice
  const selectedVoice = 'Aoede';
  final client = HttpClient();

  int successCount = 0;
  final results = <String, bool>{};

  for (int i = 0; i < sampleItems.length; i++) {
    final item = sampleItems[i];
    stdout.write('[${i + 1}/${sampleItems.length}] Generating Amharic audio for "${item.labelAm}" (${item.labelEn})... ');

    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent?key=$apiKey',
      );

      final request = await client.postUrl(url);
      request.headers.contentType = ContentType.json;

      final payload = {
        'contents': [
          {
            'parts': [
              {
                'text': 'Speak in Amharic clearly: ${item.labelAm} (${item.phonetic})'
              }
            ]
          }
        ],
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'voiceConfig': {
              'prebuiltVoiceConfig': {
                'voiceName': selectedVoice,
              }
            }
          }
        }
      };

      request.write(jsonEncode(payload));
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();

      if (response.statusCode != 200) {
        print('FAILED (HTTP ${response.statusCode})');
        print('  Details: $responseBody');
        results[item.labelAm] = false;
        continue;
      }

      final json = jsonDecode(responseBody) as Map<String, dynamic>;
      final candidates = json['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        print('FAILED (No candidates returned)');
        results[item.labelAm] = false;
        continue;
      }

      final firstCandidate = candidates[0];
      final parts = firstCandidate['content']?['parts'] as List?;
      String? base64Audio;
      String? mimeType;

      if (parts != null) {
        for (final p in parts) {
          if (p is Map && p['inlineData'] != null) {
            base64Audio = p['inlineData']['data'] as String?;
            mimeType = p['inlineData']['mimeType'] as String?;
            break;
          }
        }
      }

      if (base64Audio == null) {
        print('FAILED (finishReason: ${firstCandidate['finishReason']})');
        results[item.labelAm] = false;
        continue;
      }

      final rawBytes = base64Decode(base64Audio);
      Uint8List finalAudioBytes;

      if (mimeType != null && mimeType.contains('pcm')) {
        // Prepend 44-byte WAV header for 24kHz 16-bit mono PCM
        final header = createWavHeader(rawBytes.length, sampleRate: 24000);
        finalAudioBytes = Uint8List(header.length + rawBytes.length);
        finalAudioBytes.setRange(0, header.length, header);
        finalAudioBytes.setRange(header.length, finalAudioBytes.length, rawBytes);
      } else {
        finalAudioBytes = rawBytes;
      }

      // Save to all mapped target file paths
      for (final fileName in item.fileNames) {
        final file = File('${outputDir.path}/$fileName');
        await file.writeAsBytes(finalAudioBytes);
      }

      print('SUCCESS (${(finalAudioBytes.length / 1024).toStringAsFixed(1)} KB, voice: $selectedVoice)');
      successCount++;
      results[item.labelAm] = true;

      // Small delay between requests to stay well within free tier limits
      await Future<void>.delayed(const Duration(milliseconds: 600));
    } catch (e) {
      print('FAILED (Exception: $e)');
      results[item.labelAm] = false;
    }
  }

  client.close();

  print('\n=== SUMMARY ===');
  print('Successfully generated: $successCount / ${sampleItems.length}');
  for (final entry in results.entries) {
    print('  ${entry.key}: ${entry.value ? "✓ OK" : "✗ FAILED"}');
  }
}
