import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data/models.dart';

/// Plays recorded Amharic voice clips one after another so any composed sentence is speakable.
///
/// Ensures rock-solid reliability:
/// - Resolves asset and local recorded audio paths with multiple fallback strategies.
/// - Validates file existence and non-zero byte size to avoid playing corrupt audio.
/// - Prevents overlapping playback via generational cancellation.
/// - Rapid repeated taps predictably interrupt previous playback and restart immediately.
/// - Strict sequential (FIFO) sentence playback following word order.
/// - Missing or corrupted clips are skipped gracefully without stalling or crashing.
/// - Returns a [Future<bool>] from [speak] indicating whether any audio actually played,
///   preventing silent failures from being mistaken for successful speech.
class AudioService {
  AudioService({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    _initPlayer();
  }

  final AudioPlayer _player;
  final Map<String, bool> _assetExists = {};
  int _currentGen = 0;
  Completer<void>? _itemCompleter;
  bool _isDisposed = false;

  /// Indicates whether speech is currently in progress.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  /// Holds the last playback error message for diagnostics/logging, or null if healthy.
  final ValueNotifier<String?> lastPlaybackError = ValueNotifier<String?>(null);

  Future<void> _initPlayer() async {
    try {
      if (!kIsWeb) {
        await _player.setPlayerMode(PlayerMode.lowLatency);
      }
    } catch (_) {
      // In tests or environments without native SoundPool, ignore error.
    }
  }

  /// Determines if a path refers to a local file on the device filesystem.
  bool _isDeviceFile(String path) {
    if (kIsWeb || path.isEmpty) return false;
    return path.startsWith('/') ||
        path.startsWith(r'\') ||
        (path.length > 2 && path[1] == ':');
  }

  /// Speaks a sequence of [items] sequentially in exact order.
  ///
  /// Returns `true` if at least one audio clip was successfully played.
  /// Returns `false` if [items] is empty, all audio clips were missing/corrupt,
  /// or playback was superseded/cancelled before any sound played.
  Future<bool> speak(List<Item> items, {int gapMs = 80}) async {
    if (_isDisposed || items.isEmpty) {
      if (!_isDisposed) speaking.value = false;
      return false;
    }

    final gen = ++_currentGen;

    // Interrupt any active in-flight word completer immediately
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;

    speaking.value = true;

    try {
      await _player.stop();
    } catch (_) {}

    // Check if superseded during stop
    if (gen != _currentGen || _isDisposed) return false;

    bool playedAny = false;

    try {
      for (int i = 0; i < items.length; i++) {
        if (gen != _currentGen || _isDisposed) break;

        final item = items[i];
        final source = await _sourceFor(item);

        if (gen != _currentGen || _isDisposed) break;
        if (source == null) continue;

        final completer = Completer<void>();
        _itemCompleter = completer;

        StreamSubscription<void>? completeSub;
        StreamSubscription<PlayerState>? stateSub;

        void finish() {
          if (!completer.isCompleted) completer.complete();
        }

        completeSub = _player.onPlayerComplete.listen(
          (_) => finish(),
          onError: (_) => finish(),
          onDone: () => finish(),
          cancelOnError: true,
        );

        stateSub = _player.onPlayerStateChanged.listen(
          (state) {
            if (state == PlayerState.completed || state == PlayerState.stopped) {
              finish();
            }
          },
          onError: (_) => finish(),
          cancelOnError: true,
        );

        try {
          await _player.play(source);
          playedAny = true;

          // Short AAC words are typically 0.5 - 2s. Timeout safeguards against frozen native handles.
          await completer.future.timeout(
            const Duration(milliseconds: 3500),
            onTimeout: () {},
          );
        } catch (e) {
          if (!_isDisposed) {
            lastPlaybackError.value = 'Failed to play ${item.labelAm}: $e';
          }
        } finally {
          await completeSub.cancel();
          await stateSub.cancel();
          if (_itemCompleter == completer) {
            _itemCompleter = null;
          }
        }

        if (gen != _currentGen || _isDisposed) break;

        // Gap between words in a sentence
        if (gapMs > 0 && i < items.length - 1) {
          await Future<void>.delayed(Duration(milliseconds: gapMs));
        }
      }
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }

    return playedAny;
  }

  /// Immediately interrupts any active speech playback.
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

  /// Checks if an item has a playable, non-empty audio file either locally on device or bundled in assets.
  Future<bool> hasClip(Item item) async {
    if (_isDisposed) return false;
    final source = await _sourceFor(item);
    return source != null;
  }

  /// Resolves the playable [Source] for an item.
  ///
  /// Verifies file existence and non-zero size for local recordings,
  /// and bundle existence for asset audio clips.
  Future<Source?> _sourceFor(Item item) async {
    final path = item.audioPath;

    // 1. Device file (e.g. custom recorded voice clip from MediaStore)
    if (path != null && _isDeviceFile(path)) {
      try {
        final file = File(path);
        if (file.existsSync() && file.lengthSync() > 0) {
          return DeviceFileSource(path);
        }
      } catch (_) {
        // Corrupted or inaccessible local file
      }

      // If custom file is invalid or missing, attempt fallback to seed asset if item has a slug
      final assetFallback = await _resolveAssetPath(item);
      return assetFallback != null ? AssetSource(assetFallback) : null;
    }

    // 2. Bundled seed asset clip
    final resolved = await _resolveAssetPath(item);
    return resolved != null ? AssetSource(resolved) : null;
  }

  /// Resolves the asset path for an item, normalizing prefixes and candidate slug variations.
  Future<String?> _resolveAssetPath(Item item) async {
    final raw = item.audioPath;
    final s = item.slug ?? '';
    final cleanSlug = s.contains('.') ? s.split('.').last : s;

    final candidates = <String>{};

    if (raw != null && raw.isNotEmpty && !_isDeviceFile(raw)) {
      var norm = raw;
      if (norm.startsWith('assets/')) {
        norm = norm.substring(7);
      }
      candidates.add(norm);

      if (!norm.contains('.')) {
        candidates.add('$norm.mp3');
      }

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

  /// Verifies that the asset exists and is non-empty.
  Future<bool> _checkAsset(String path) async {
    try {
      final byteData = await rootBundle.load('assets/$path');
      return byteData.lengthInBytes > 0;
    } catch (_) {
      try {
        if (!kIsWeb) {
          final f = File('assets/$path');
          return f.existsSync() && f.lengthSync() > 0;
        }
      } catch (_) {}
      return false;
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _currentGen++;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    try {
      _player.stop();
    } catch (_) {}
    try {
      speaking.dispose();
    } catch (_) {}
    try {
      lastPlaybackError.dispose();
    } catch (_) {}
    try {
      _player.dispose();
    } catch (_) {}
  }
}
