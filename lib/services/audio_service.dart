import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data/models.dart';

/// Plays recorded clips one after another so any composed message is speakable.
/// Missing clips are skipped instead of stalling the sequence.
class AudioService {
  final AudioPlayer _player = AudioPlayer();
  final Map<String, bool> _assetExists = {};
  bool _cancelled = false;

  Future<void> speak(List<Item> items) async {
    _cancelled = false;
    await _player.stop();
    for (final item in items) {
      if (_cancelled) break;
      final source = await _sourceFor(item);
      if (source == null) continue;
      try {
        final done = _player.onPlayerComplete.first;
        await _player.play(source);
        await done.timeout(const Duration(seconds: 10), onTimeout: () {});
      } catch (_) {
        // Skip a clip that fails to play.
      }
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  Future<void> stop() async {
    _cancelled = true;
    await _player.stop();
  }

  Future<Source?> _sourceFor(Item item) async {
    final path = item.audioPath;
    if (path == null) return null;
    if (path.startsWith('/')) return DeviceFileSource(path);
    final exists = _assetExists[path] ??= await _checkAsset(path);
    return exists ? AssetSource(path) : null;
  }

  Future<bool> _checkAsset(String path) async {
    try {
      await rootBundle.load('assets/$path');
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() => _player.dispose();
}
