import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

Future<Source?> readVoicePackSourceImpl(String packId, String filename) async =>
    null;

Future<Uint8List?> readVoicePackBytesImpl(
        String packId, String filename) async =>
    null;

Future<bool> hasVoicePackFileImpl(String packId, String filename) async => false;

Future<void> storeVoicePackFileImpl(
  String packId,
  String filename,
  Uint8List bytes,
) async {}

Future<void> deleteVoicePackImpl(String packId) async {}
