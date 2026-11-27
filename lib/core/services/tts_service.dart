import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Current playback state of the Text-to-Speech engine.
enum TtsState { idle, playing, stopped, paused, error }

/// Centralized Text-to-Speech (TTS) service for VoiceBridge.
///
/// Provides accessible, high-contrast spoken feedback, audio welcome messages,
/// and speech queue management for visually impaired users.
class TtsService {
  static final TtsService _instance = TtsService._internal();

  /// Singleton accessor for app-wide speech synthesis.
  static TtsService get instance => _instance;

  final FlutterTts _flutterTts;
  bool _isInitialized = false;

  final ValueNotifier<TtsState> _stateNotifier = ValueNotifier<TtsState>(
    TtsState.idle,
  );
  final ValueNotifier<String?> _lastSpokenText = ValueNotifier<String?>(null);

  Completer<void>? _currentSpeakCompleter;

  TtsService._internal({FlutterTts? flutterTts})
    : _flutterTts = flutterTts ?? FlutterTts();

  /// Factory constructor allowing injection for testing.
  factory TtsService({FlutterTts? flutterTts}) {
    if (flutterTts != null) {
      return TtsService._internal(flutterTts: flutterTts);
    }
    return _instance;
  }

  /// Observable TTS playback state.
  ValueListenable<TtsState> get stateNotifier => _stateNotifier;

  /// Observable last spoken utterance.
  ValueListenable<String?> get lastSpokenText => _lastSpokenText;

  /// Current state getter.
  TtsState get currentState => _stateNotifier.value;

  /// Whether TTS is actively outputting speech.
  bool get isSpeaking => _stateNotifier.value == TtsState.playing;

  /// Initializes the TTS engine with accessible speech defaults.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Accessible speed and pitch conventions (clear, measured, natural)
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      try {
        await _flutterTts.awaitSpeakCompletion(true);
      } catch (_) {}

      _flutterTts.setStartHandler(() {
        _stateNotifier.value = TtsState.playing;
      });

      _flutterTts.setCompletionHandler(() {
        _stateNotifier.value = TtsState.stopped;
        _resolveCompleter();
      });

      _flutterTts.setCancelHandler(() {
        _stateNotifier.value = TtsState.stopped;
        _resolveCompleter();
      });

      _flutterTts.setErrorHandler((dynamic message) {
        debugPrint('TtsService error: $message');
        _stateNotifier.value = TtsState.error;
        _resolveCompleter();
      });

      _isInitialized = true;
    } catch (e) {
      debugPrint('Failed to initialize TtsService: $e');
      _stateNotifier.value = TtsState.error;
    }
  }

  void _resolveCompleter() {
    if (_currentSpeakCompleter != null &&
        !_currentSpeakCompleter!.isCompleted) {
      _currentSpeakCompleter!.complete();
    }
  }

  /// Speaks the provided [text] immediately, canceling any ongoing speech.
  Future<void> speak(String text) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;

    if (!_isInitialized) {
      await initialize();
    }

    try {
      // Stop ongoing utterance before speaking new message
      await _flutterTts.stop();
      _resolveCompleter();
      _lastSpokenText.value = cleanText;
      _stateNotifier.value = TtsState.playing;
      await _flutterTts.speak(cleanText);
    } catch (e) {
      debugPrint('Error speaking text: $e');
      _stateNotifier.value = TtsState.error;
      _resolveCompleter();
    }
  }

  /// Speaks the provided [text] and waits until speech playback concludes or times out.
  ///
  /// Guarantees mutual exclusivity between speech output and subsequent microphone capture.
  Future<void> speakAndWait(
    String text, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;

    if (!_isInitialized) {
      await initialize();
    }

    _resolveCompleter();
    final completer = Completer<void>();
    _currentSpeakCompleter = completer;

    try {
      await _flutterTts.stop();
      _lastSpokenText.value = cleanText;
      _stateNotifier.value = TtsState.playing;
      await _flutterTts.speak(cleanText);

      await completer.future.timeout(
        timeout,
        onTimeout: () {
          _resolveCompleter();
        },
      );
    } catch (e) {
      debugPrint('Error in speakAndWait: $e');
      _stateNotifier.value = TtsState.error;
      _resolveCompleter();
    }
  }

  /// Announces the official VoiceBridge audio welcome message.
  Future<void> speakWelcomeMessage() async {
    await speak(
      'Welcome to VoiceBridge. Voice-based accessible communication system. '
      'Tap Start speaking to begin, or choose Send SMS, Send Email, or Help.',
    );
  }

  /// Immediately interrupts and stops ongoing speech.
  Future<void> stop() async {
    try {
      await _flutterTts.stop();
      _resolveCompleter();
      _stateNotifier.value = TtsState.stopped;
    } catch (e) {
      debugPrint('Error stopping TTS: $e');
    }
  }

  /// Disposes of listeners and halts speech.
  void dispose() {
    stop();
    _stateNotifier.dispose();
    _lastSpokenText.dispose();
  }
}
