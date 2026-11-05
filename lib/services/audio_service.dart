import 'dart:async';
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
  Completer<void>? _itemCompleter;
  bool _isDisposed = false;

  /// Indicates whether speech is currently in progress.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  Future<void> _initPlayer() async {
    try {
      if (!kIsWeb) {
        await _player.setPlayerMode(PlayerMode.lowLatency);
      }
    } catch (_) {
      // In tests or environments without native SoundPool, ignore error.
    }
  }

  Future<void> speak(List<Item> items, {int gapMs = 80}) async {
    final gen = ++_currentGen;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;

    speaking.value = true;
    try {
      await _player.stop();
      for (final item in items) {
        if (gen != _currentGen) break;
        final source = await _sourceFor(item);
        if (gen != _currentGen) break;
        if (source == null) continue;
        try {
          final completer = Completer<void>();
          _itemCompleter = completer;
          final sub = _player.onPlayerComplete.listen(
            (_) {
              if (!completer.isCompleted) completer.complete();
            },
            onError: (_) {
              if (!completer.isCompleted) completer.complete();
            },
            onDone: () {
              if (!completer.isCompleted) completer.complete();
            },
            cancelOnError: true,
          );
          try {
            await _player.play(source);
            await completer.future.timeout(
              const Duration(seconds: 4),
              onTimeout: () {},
            );
          } finally {
            await sub.cancel();
            if (_itemCompleter == completer) {
              _itemCompleter = null;
            }
          }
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
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    try {
      await _player.stop();
    } catch (_) {}
    if (!_isDisposed) {
      speaking.value = false;
    }
  }

  /// Resolves the playable asset path for an item, normalizing prefixes and candidate slug variations.
  Future<String?> _resolveAssetPath(Item item) async {
    final raw = item.audioPath;
    final s = item.slug ?? '';
    final cleanSlug = s.contains('.') ? s.split('.').last : s;

    final candidates = <String>{};

    if (raw != null && raw.isNotEmpty) {
      var norm = raw;
      if (norm.startsWith('assets/')) {
        norm = norm.substring(7);
      }
      candidates.add(norm);

      // Handle dot-prefixed category paths like "audio/am/home.yes.mp3" -> "audio/am/yes.mp3"
      final parts = norm.split('/');
      final filename = parts.last;
      if (filename.contains('.')) {
        final dotParts = filename.split('.');
        if (dotParts.length > 2) {
          final cleanFilename = '${dotParts[dotParts.length - 2]}.${dotParts.last}';
          final dir = parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : 'audio/am';
          candidates.add('$dir/$cleanFilename');
        }
      }
    }

    if (cleanSlug.isNotEmpty) {
      candidates.add('audio/am/$cleanSlug.mp3');
    }
    if (s.isNotEmpty) {
      candidates.add('audio/am/$s.mp3');
    }

    for (final c in candidates) {
      final exists = _assetExists[c] ??= await _checkAsset(c);
      if (exists) return c;
    }
    return null;
  }

  /// Checks if an item has a playable audio file either locally or in assets.
  Future<bool> hasClip(Item item) async {
    final path = item.audioPath;
    if (!kIsWeb && path != null && (path.startsWith('/') || (path.length > 2 && path[1] == ':'))) {
      try {
        return File(path).existsSync();
      } catch (_) {
        return false;
      }
    }
    final resolved = await _resolveAssetPath(item);
    return resolved != null;
  }

  Future<Source?> _sourceFor(Item item) async {
    final path = item.audioPath;
    if (!kIsWeb && path != null && (path.startsWith('/') || (path.length > 2 && path[1] == ':'))) {
      return DeviceFileSource(path);
    }
    final resolved = await _resolveAssetPath(item);
    return resolved != null ? AssetSource(resolved) : null;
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
    _isDisposed = true;
    _itemCompleter?.complete();
    _itemCompleter = null;
    try {
      _player.stop();
    } catch (_) {}
    speaking.dispose();
    _player.dispose();
  }
}
