import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';

/// Reusable speech recognition service for VoiceBridge.
///
/// Encapsulates SpeechToText initialization, microphone permission checking,
/// language resolution (preferring en_IN), error handling, and session lifecycles.
class SttService {
  static final SttService _instance = SttService._internal();

  /// Singleton instance accessor.
  static SttService get instance => _instance;

  final SpeechToText _speechToText;
  bool _isInitialized = false;
  String? _preferredLocaleId;

  // Active listeners dynamically updated on each session
  Function(String status)? _activeStatusListener;
  Function(SpeechRecognitionError error)? _activeErrorListener;

  SttService._internal({SpeechToText? speechToText})
    : _speechToText = speechToText ?? SpeechToText();

  /// Factory allowing injection of a mock [SpeechToText] instance for testing.
  factory SttService({SpeechToText? speechToText}) {
    if (speechToText != null) {
      return SttService._internal(speechToText: speechToText);
    }
    return _instance;
  }

  /// Whether the speech recognizer has been successfully initialized.
  bool get isInitialized => _isInitialized;

  /// Whether the speech recognizer is currently available on the device.
  bool get isAvailable => _speechToText.isAvailable;

  /// Whether the microphone is actively capturing audio.
  bool get isListening => _speechToText.isListening;

  /// Whether microphone permission was granted.
  Future<bool> get hasPermission => _speechToText.hasPermission;

  /// The active locale ID used for recognition.
  String? get activeLocaleId => _preferredLocaleId;

  /// Initializes the speech recognition engine and resolves available locales.
  ///
  /// Prefers English (India) [en_IN] if supported, falling back to [en_US],
  /// any available English locale, or device system default.
  Future<bool> initialize({
    Function(String status)? onStatus,
    Function(SpeechRecognitionError error)? onError,
  }) async {
    _activeStatusListener = onStatus;
    _activeErrorListener = onError;

    if (_isInitialized && _speechToText.isAvailable) {
      return true;
    }

    try {
      final available = await _speechToText.initialize(
        onStatus: (status) {
          debugPrint('SttService status: $status');
          _activeStatusListener?.call(status);
        },
        onError: (error) {
          debugPrint(
            'SttService error: ${error.errorMsg} (${error.permanent})',
          );
          _activeErrorListener?.call(error);
        },
        debugLogging: kDebugMode,
      );

      if (available) {
        _isInitialized = true;
        await _resolvePreferredLocale();
      }

      return available;
    } catch (e) {
      debugPrint('SttService initialize exception: $e');
      _isInitialized = false;
      return false;
    }
  }

  /// Resolves the optimal English locale, prioritizing English (India).
  Future<void> _resolvePreferredLocale() async {
    try {
      final locales = await _speechToText.locales();
      if (locales.isEmpty) {
        final systemLocale = await _speechToText.systemLocale();
        _preferredLocaleId = systemLocale?.localeId;
        return;
      }

      // Check for English (India)
      for (final locale in locales) {
        final id = locale.localeId.toLowerCase().replaceAll('-', '_');
        if (id == 'en_in') {
          _preferredLocaleId = locale.localeId;
          return;
        }
      }

      // Fallback to English (US)
      for (final locale in locales) {
        final id = locale.localeId.toLowerCase().replaceAll('-', '_');
        if (id == 'en_us') {
          _preferredLocaleId = locale.localeId;
          return;
        }
      }

      // Fallback to any English locale
      for (final locale in locales) {
        if (locale.localeId.toLowerCase().startsWith('en')) {
          _preferredLocaleId = locale.localeId;
          return;
        }
      }

      // Device system default
      final systemLocale = await _speechToText.systemLocale();
      _preferredLocaleId = systemLocale?.localeId ?? locales.first.localeId;
    } catch (e) {
      debugPrint('Error resolving STT locale: $e');
      _preferredLocaleId = 'en_IN';
    }
  }

  /// Starts an active speech recognition session tailored to [context].
  ///
  /// Returns `true` if listening started successfully.
  Future<bool> startListening({
    required Function(String recognizedWords, bool isFinal) onResult,
    required Function(String status) onStatus,
    required Function(SpeechRecognitionError error) onError,
    SpeechRecognitionContext? context,
    Duration? listenFor,
    Duration? pauseFor,
  }) async {
    _activeStatusListener = onStatus;
    _activeErrorListener = onError;

    if (!_isInitialized) {
      final initialized = await initialize(
        onStatus: onStatus,
        onError: onError,
      );
      if (!initialized) return false;
    }

    if (_speechToText.isListening) {
      await stopListening();
    }

    final config = context != null
        ? SpeechRecognitionConfig.forContext(context)
        : SpeechRecognitionConfig(
            listenFor: listenFor ?? const Duration(seconds: 15),
            pauseFor: pauseFor ?? const Duration(seconds: 3),
            listenMode: ListenMode.confirmation,
          );

    try {
      await _speechToText.listen(
        onResult: (result) {
          onResult(result.recognizedWords, result.finalResult);
        },
        listenOptions: SpeechListenOptions(
          localeId: _preferredLocaleId,
          partialResults: true,
          cancelOnError: true,
          listenMode: config.listenMode,
          listenFor: config.listenFor,
          pauseFor: config.pauseFor,
        ),
      );

      return true;
    } catch (e) {
      debugPrint('SttService listen exception: $e');
      return false;
    }
  }

  /// Stops speech listening while permitting final recognition delivery.
  Future<void> stopListening() async {
    try {
      if (_speechToText.isListening) {
        await _speechToText.stop();
      }
    } catch (e) {
      debugPrint('Error stopping STT: $e');
    }
  }

  /// Cancels speech recognition and discards active audio input.
  Future<void> cancelListening() async {
    try {
      if (_speechToText.isListening) {
        await _speechToText.cancel();
      }
    } catch (e) {
      debugPrint('Error cancelling STT: $e');
    }
  }

  /// Cleanly shuts down the recognizer instance.
  void dispose() {
    cancelListening();
  }
}
