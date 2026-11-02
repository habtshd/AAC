import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data/models.dart';

/// Plays recorded clips one after another so any composed message is speakable.
/// Missing clips are skipped instead of stalling the sequence.
class AudioService {
  AudioService() {
    _initPlayer();
  }

  final AudioPlayer _player = AudioPlayer();
  final Map<String, bool> _assetExists = {};
  int _currentGen = 0;

  /// Indicates whether speech is currently in progress.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  Future<void> _initPlayer() async {
    try {
      await _player.setPlayerMode(PlayerMode.lowLatency);
    } catch (_) {
      // In tests or environments without native SoundPool, ignore error.
    }
  }

  Future<void> speak(List<Item> items, {int gapMs = 80}) async {
    final gen = ++_currentGen;
    speaking.value = true;
    try {
      await _player.stop();
      for (final item in items) {
        if (gen != _currentGen) break;
        final source = await _sourceFor(item);
        if (gen != _currentGen) break;
        if (source == null) continue;
        try {
          final done = _player.onPlayerComplete.first;
          await _player.play(source);
          await done.timeout(const Duration(seconds: 10), onTimeout: () {});
        } catch (_) {
          // Skip a clip that fails to play.
        }
        if (gen != _currentGen) break;
        if (gapMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: gapMs));
        }
      }
    } finally {
      if (gen == _currentGen) {
        speaking.value = false;
      }
    }
  }

  Future<void> stop() async {
    _currentGen++;
    await _player.stop();
    speaking.value = false;
  }

  /// Checks if an item has a playable audio file either locally or in assets.
  Future<bool> hasClip(Item item) async {
    final path = item.audioPath;
    if (path == null) return false;
    if (!kIsWeb && (path.startsWith('/') || (path.length > 2 && path[1] == ':'))) {
      try {
        return File(path).existsSync();
      } catch (_) {
        return false;
      }
    }
    return _assetExists[path] ??= await _checkAsset(path);
  }

  Future<Source?> _sourceFor(Item item) async {
    final path = item.audioPath;
    if (path == null) return null;
    if (!kIsWeb && (path.startsWith('/') || (path.length > 2 && path[1] == ':'))) {
      return DeviceFileSource(path);
    }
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

  void dispose() {
    speaking.dispose();
    _player.dispose();
  }
}
