import 'dart:typed_data';

import 'male_voice_store_stub.dart'
    if (dart.library.js_interop) 'male_voice_store_web.dart'
    if (dart.library.io) 'male_voice_store_io.dart';

/// Keeps server male-voice clips on the device, so each word is downloaded
/// once and later taps speak at once, even after the app restarts.
///
/// Bump [maleVoiceStoreVersion] whenever the server's voice or generation
/// changes, so clips made the old way are not played again.
const maleVoiceStoreVersion = 'am-nahom.om-bikila.ti-berhane.v2';

/// The stored clip for [key] (language + text), or null.
Future<Uint8List?> readStoredMaleVoice(String key) =>
    readStoredMaleVoiceImpl('$maleVoiceStoreVersion|$key');

/// Stores [bytes] for [key]. Failures are ignored: the clip is simply
/// downloaded again next time.
Future<void> storeMaleVoice(String key, Uint8List bytes) =>
    storeMaleVoiceImpl('$maleVoiceStoreVersion|$key', bytes);
