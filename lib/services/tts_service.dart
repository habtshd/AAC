import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Represents the status of the offline Amharic TTS engine on the Android device.
enum TtsVoiceStatus {
  /// Offline Amharic voice pack is installed and ready for on-device synthesis.
  available,

  /// TTS engine exists (e.g. Google Speech Services), but Amharic voice files
  /// have not been downloaded in Android settings.
  missingData,

  /// Device TTS engine has no support for the Amharic language.
  notSupported,

  /// Voice requires an active internet connection. Offline AAC rejects this
  /// to maintain 100% offline privacy and prevent cloud service dependencies.
  networkRequired,

  /// TTS engine is still initializing or unavailable.
  notInitialized,

  /// Platform does not support native Android TextToSpeech (e.g. desktop test harness).
  unsupportedPlatform,
}

/// Abstract contract for text-to-speech fallback in the AAC app.
abstract class TtsService {
  ValueNotifier<TtsVoiceStatus> get statusNotifier;
  ValueNotifier<bool> get isSpeaking;
  ValueNotifier<String?> get lastVisualFeedback;

  Future<TtsVoiceStatus> checkStatus();
  Future<bool> isAmharicAvailable();
  Future<bool> speak(String text);
  Future<void> stop();
  Future<void> openTtsSettings();
  void dispose();
}

/// Native implementation communicating with Android's [TextToSpeech] engine via [MethodChannel].
class MethodChannelTtsService implements TtsService {
  MethodChannelTtsService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('et.aac/tts') {
    _channel.setMethodCallHandler(_handleMethodCall);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      checkStatus();
    } else {
      statusNotifier.value = TtsVoiceStatus.unsupportedPlatform;
    }
  }

  final MethodChannel _channel;
  Completer<void>? _utteranceCompleter;
  bool _isDisposed = false;

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.notInitialized);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onUtteranceStart':
        if (!_isDisposed) isSpeaking.value = true;
        break;
      case 'onUtteranceDone':
      case 'onUtteranceError':
        if (!_isDisposed) isSpeaking.value = false;
        if (_utteranceCompleter?.isCompleted == false) {
          _utteranceCompleter!.complete();
        }
        break;
    }
  }

  @override
  Future<TtsVoiceStatus> checkStatus() async {
    if (_isDisposed) return TtsVoiceStatus.notInitialized;
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android)) {
      statusNotifier.value = TtsVoiceStatus.unsupportedPlatform;
      return TtsVoiceStatus.unsupportedPlatform;
    }

    try {
      final statusStr = await _channel.invokeMethod<String>('checkAmharicStatus');
      final status = _parseStatus(statusStr);
      if (!_isDisposed) {
        statusNotifier.value = status;
      }
      return status;
    } catch (_) {
      if (!_isDisposed) {
        statusNotifier.value = TtsVoiceStatus.notSupported;
      }
      return TtsVoiceStatus.notSupported;
    }
  }

  TtsVoiceStatus _parseStatus(String? statusStr) {
    switch (statusStr) {
      case 'available':
        return TtsVoiceStatus.available;
      case 'missing_data':
        return TtsVoiceStatus.missingData;
      case 'network_required':
        return TtsVoiceStatus.networkRequired;
      case 'not_supported':
        return TtsVoiceStatus.notSupported;
      default:
        return TtsVoiceStatus.notInitialized;
    }
  }

  @override
  Future<bool> isAmharicAvailable() async {
    final status = await checkStatus();
    return status == TtsVoiceStatus.available;
  }

  @override
  Future<bool> speak(String text) async {
    if (_isDisposed) return false;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    final status = await checkStatus();
    if (status != TtsVoiceStatus.available) {
      _reportVisualFeedback(trimmed, status);
      return false;
    }

    // Cancel any previous utterance completer
    if (_utteranceCompleter?.isCompleted == false) {
      _utteranceCompleter!.complete();
    }
    final completer = Completer<void>();
    _utteranceCompleter = completer;

    final uttId = 'utt_${DateTime.now().microsecondsSinceEpoch}';

    try {
      if (!_isDisposed) isSpeaking.value = true;
      final started = await _channel.invokeMethod<bool>('speak', {
        'text': trimmed,
        'utteranceId': uttId,
      });

      if (started != true) {
        if (!_isDisposed) isSpeaking.value = false;
        return false;
      }

      // Safeguard against frozen TTS utterance callbacks
      await completer.future.timeout(
        const Duration(milliseconds: 3500),
        onTimeout: () {},
      );

      return true;
    } catch (e) {
      if (!_isDisposed) isSpeaking.value = false;
      return false;
    } finally {
      if (_utteranceCompleter == completer) {
        _utteranceCompleter = null;
      }
      if (!_isDisposed) isSpeaking.value = false;
    }
  }

  void _reportVisualFeedback(String text, TtsVoiceStatus status) {
    if (_isDisposed) return;
    String message;
    switch (status) {
      case TtsVoiceStatus.missingData:
        message = 'የአማርኛ ድምፅ አልተጫነም: "$text" (Amharic voice pack missing on device)';
        break;
      case TtsVoiceStatus.networkRequired:
        message = 'ከመስመር ውጭ ድምፅ አልተገኘም: "$text" (Offline Amharic voice required)';
        break;
      case TtsVoiceStatus.notSupported:
      case TtsVoiceStatus.unsupportedPlatform:
      case TtsVoiceStatus.notInitialized:
        message = 'ድምፅ አይደገፍም: "$text" (Amharic speech not supported on device)';
        break;
      case TtsVoiceStatus.available:
        return;
    }
    lastVisualFeedback.value = message;
  }

  @override
  Future<void> stop() async {
    if (_utteranceCompleter?.isCompleted == false) {
      _utteranceCompleter!.complete();
    }
    _utteranceCompleter = null;

    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}

    if (!_isDisposed) isSpeaking.value = false;
  }

  @override
  Future<void> openTtsSettings() async {
    try {
      await _channel.invokeMethod<bool>('openTtsSettings');
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    if (_utteranceCompleter?.isCompleted == false) {
      _utteranceCompleter!.complete();
    }
    _utteranceCompleter = null;
    try {
      statusNotifier.dispose();
    } catch (_) {}
    try {
      isSpeaking.dispose();
    } catch (_) {}
    try {
      lastVisualFeedback.dispose();
    } catch (_) {}
  }
}
