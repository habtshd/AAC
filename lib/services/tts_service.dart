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
  ValueNotifier<TtsVoiceStatus> get englishStatusNotifier;
  ValueNotifier<bool> get isSpeaking;
  ValueNotifier<String?> get lastVisualFeedback;

  Future<TtsVoiceStatus> checkStatus({String language = 'am'});
  Future<bool> isAmharicAvailable();
  Future<bool> isLanguageAvailable(String language);
  Future<bool> speak(String text, {String language = 'am'});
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
      checkStatus(language: 'am');
      checkStatus(language: 'en');
    } else {
      statusNotifier.value = TtsVoiceStatus.unsupportedPlatform;
      englishStatusNotifier.value = TtsVoiceStatus.unsupportedPlatform;
    }
  }

  final MethodChannel _channel;
  Completer<void>? _utteranceCompleter;
  bool _isDisposed = false;

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.notInitialized);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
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
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async {
    if (_isDisposed) return TtsVoiceStatus.notInitialized;
    final targetNotifier =
        language == 'en' ? englishStatusNotifier : statusNotifier;
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android)) {
      targetNotifier.value = TtsVoiceStatus.unsupportedPlatform;
      return TtsVoiceStatus.unsupportedPlatform;
    }

    try {
      final String? statusStr;
      if (language == 'en') {
        statusStr = await _channel.invokeMethod<String>(
          'checkLanguageStatus',
          {'language': 'en'},
        );
      } else {
        statusStr = await _channel.invokeMethod<String>('checkAmharicStatus');
      }
      final status = _parseStatus(statusStr);
      if (!_isDisposed) {
        targetNotifier.value = status;
      }
      return status;
    } catch (_) {
      if (!_isDisposed) {
        targetNotifier.value = TtsVoiceStatus.notSupported;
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
    final status = await checkStatus(language: 'am');
    return status == TtsVoiceStatus.available;
  }

  @override
  Future<bool> isLanguageAvailable(String language) async {
    final status = await checkStatus(language: language);
    return status == TtsVoiceStatus.available;
  }

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    if (_isDisposed) return false;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    final status = await checkStatus(language: language);
    if (status != TtsVoiceStatus.available) {
      _reportVisualFeedback(trimmed, status, language: language);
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
        'language': language,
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

  void _reportVisualFeedback(
    String text,
    TtsVoiceStatus status, {
    String language = 'am',
  }) {
    if (_isDisposed) return;
    final langName = language == 'en' ? 'English' : 'Amharic';
    String message;
    switch (status) {
      case TtsVoiceStatus.missingData:
        message = language == 'en'
            ? 'English voice pack missing on device: "$text"'
            : 'የአማርኛ ድምፅ አልተጫነም: "$text" ($langName voice pack missing on device)';
        break;
      case TtsVoiceStatus.networkRequired:
        message = language == 'en'
            ? 'Offline English voice required: "$text"'
            : 'ከመስመር ውጭ ድምፅ አልተገኘም: "$text" (Offline $langName voice required)';
        break;
      case TtsVoiceStatus.notSupported:
      case TtsVoiceStatus.unsupportedPlatform:
      case TtsVoiceStatus.notInitialized:
        message = language == 'en'
            ? 'English speech not supported on device: "$text"'
            : 'ድምፅ አይደገፍም: "$text" ($langName speech not supported on device)';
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
      englishStatusNotifier.dispose();
    } catch (_) {}
    try {
      isSpeaking.dispose();
    } catch (_) {}
    try {
      lastVisualFeedback.dispose();
    } catch (_) {}
  }
}
