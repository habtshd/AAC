import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import 'voice_pack_store_stub.dart'
    if (dart.library.js_interop) 'voice_pack_store_web.dart'
    if (dart.library.io) 'voice_pack_store_io.dart';

/// Cross-platform offline storage for downloaded PRO voice packs.
///
/// - Android / desktop (`voice_pack_store_io.dart`): stores MP3 files under
///   `<appSupport>/voice_packs/<packId>/<filename>` and plays them via
///   [DeviceFileSource].
/// - Web (`voice_pack_store_web.dart`): stores MP3 bytes in browser Cache
///   Storage (`aac-voice-packs`) and plays them via [BytesSource].
///
/// Free-tier Amharic female clips stay bundled inside the app assets.

/// Maps an asset path like `audio/en/hello.mp3` or `audio/am/yes_male.mp3`
/// to `(packId, filename)`. Returns `null` for bundled `am` female clips.
(String packId, String filename)? voicePackForAssetPath(String assetPath) {
  var norm = assetPath.trim();
  if (norm.startsWith('assets/')) norm = norm.substring(7);
  if (!norm.startsWith('audio/')) return null;
  final parts = norm.split('/');
  if (parts.length != 3) return null;
  final lang = parts[1];
  final filename = parts[2];
  if (filename.isEmpty || !filename.endsWith('.mp3')) return null;
  if (lang == 'am_male') {
    return filename.endsWith('_male.mp3') ? ('am_male', filename) : null;
  }
  final isMale = filename.endsWith('_male.mp3');
  if (lang == 'am' && !isMale) return null;
  if (lang != 'am' && lang != 'en' && lang != 'om' && lang != 'ti') return null;
  return ('${lang}_${isMale ? 'male' : 'female'}', filename);
}

/// Every downloadable pack.
const List<String> kVoicePackIds = [
  'am_male',
  'en_female',
  'en_male',
  'om_female',
  'om_male',
  'ti_female',
  'ti_male',
];

/// Written after every clip of a pack is saved; holds the pack's version.
/// Single clips fetched while playing do not count as a downloaded pack.
const String kVoicePackCompleteMarker = '.complete';

/// Version of the downloaded pack, or null when it is not downloaded.
Future<String?> downloadedVoicePackVersion(String packId) async {
  final bytes = await readVoicePackBytes(packId, kVoicePackCompleteMarker);
  if (bytes == null) return null;
  // Older app versions wrote a single byte 1 here; those packs were version 1.
  if (bytes.length == 1 && bytes.first == 1) return '1';
  return utf8.decode(bytes, allowMalformed: true);
}

/// Bytes of a stored file, or null when it is missing.
Future<Uint8List?> readVoicePackBytes(String packId, String filename) =>
    readVoicePackBytesImpl(packId, filename);

Future<bool> isVoicePackDownloaded(String packId) =>
    hasVoicePackFile(packId, kVoicePackCompleteMarker);

/// Returns a playable [Source] for a downloaded clip, or `null` if missing.
Future<Source?> readVoicePackSource(String packId, String filename) =>
    readVoicePackSourceImpl(packId, filename);

/// Whether [filename] is already stored locally inside [packId].
Future<bool> hasVoicePackFile(String packId, String filename) =>
    hasVoicePackFileImpl(packId, filename);

/// Saves [bytes] for [filename] inside [packId].
Future<void> storeVoicePackFile(
  String packId,
  String filename,
  Uint8List bytes,
) =>
    storeVoicePackFileImpl(packId, filename, bytes);

/// Deletes all locally cached clips for [packId] to free device storage.
Future<void> deleteVoicePack(String packId) => deleteVoicePackImpl(packId);
