import 'package:flutter/foundation.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';
import 'package:voicebridge/features/speech/models/voice_command.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';
import 'package:voicebridge/features/speech/services/voice_command_service.dart';

/// State of a user-initiated voice interaction session.
enum VoiceInteractionState {
  idle,
  initializing,
  listening,
  processing,
  speaking,
  error,
}

/// Coordinates speech recognition (STT), text-to-speech feedback (TTS),
/// and voice command interpretation.
///
/// Ensures mutual exclusivity between microphone recording and speech output,
/// guards against stale callbacks, and handles user cancellation and errors.
class VoiceInteractionController {
  final SttService _sttService;
  final TtsService _ttsService;
  final VoiceCommandService _commandService;

  // Callbacks for voice commands
  VoidCallback? onOpenHelp;
  VoidCallback? onOpenSmsRecipientSelection;
  VoidCallback? onOpenEmailRecipientSelection;

  // Session guard to ensure stale callbacks do not execute
  int _activeSessionId = 0;
  bool _hasProcessedFinalResult = false;
  bool _isDisposed = false;

  final ValueNotifier<VoiceInteractionState> _stateNotifier =
      ValueNotifier<VoiceInteractionState>(VoiceInteractionState.idle);
  final ValueNotifier<String> _currentTranscript = ValueNotifier<String>('');
  final ValueNotifier<bool> _isFinalTranscript = ValueNotifier<bool>(false);
  final ValueNotifier<String> _statusMessage = ValueNotifier<String>(
    'Tap Start speaking to give a voice command.',
  );
  final ValueNotifier<VoiceCommand?> _lastCommand =
      ValueNotifier<VoiceCommand?>(null);

  VoiceInteractionController({
    SttService? sttService,
    TtsService? ttsService,
    VoiceCommandService? commandService,
    this.onOpenHelp,
    this.onOpenSmsRecipientSelection,
    this.onOpenEmailRecipientSelection,
  }) : _sttService = sttService ?? SttService.instance,
       _ttsService = ttsService ?? TtsService.instance,
       _commandService = commandService ?? const VoiceCommandService();

  ValueListenable<VoiceInteractionState> get stateNotifier => _stateNotifier;
  ValueListenable<String> get currentTranscript => _currentTranscript;
  ValueListenable<bool> get isFinalTranscript => _isFinalTranscript;
  ValueListenable<String> get statusMessage => _statusMessage;
  ValueListenable<VoiceCommand?> get lastCommand => _lastCommand;

  VoiceInteractionState get state => _stateNotifier.value;
  bool get isListening =>
      _stateNotifier.value == VoiceInteractionState.listening;

  /// Starts a fresh, guarded voice recognition session.
  Future<void> startListeningSession() async {
    if (_isDisposed) return;

    // 1. Guard against overlapping activations
    if (_stateNotifier.value == VoiceInteractionState.listening ||
        _stateNotifier.value == VoiceInteractionState.initializing ||
        _stateNotifier.value == VoiceInteractionState.processing) {
      debugPrint('Voice session already active. Ignoring repeated tap.');
      return;
    }

    // 2. Increment session ID and reset session guards
    final int sessionId = ++_activeSessionId;
    _hasProcessedFinalResult = false;
    _stateNotifier.value = VoiceInteractionState.initializing;
    _currentTranscript.value = '';
    _isFinalTranscript.value = false;
    _statusMessage.value = 'Preparing microphone...';

    // 3. Stop any existing TTS playback before touching microphone
    await _ttsService.stop();

    if (_isDisposed || sessionId != _activeSessionId) return;

    // 4. Initialize speech recognizer
    final isAvailable = await _sttService.initialize(
      onError: (error) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _handleSttError(sessionId, error.errorMsg, error.permanent);
      },
      onStatus: (status) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        debugPrint('Session $sessionId STT status: $status');
        if (status == 'notListening') {
          // Microphone stopped capturing audio; wait for final results without falsely aborting
          if (_stateNotifier.value == VoiceInteractionState.listening) {
            _stateNotifier.value = VoiceInteractionState.processing;
          }
        } else if (status == 'done') {
          if (!_hasProcessedFinalResult) {
            if (_currentTranscript.value.trim().isNotEmpty) {
              _hasProcessedFinalResult = true;
              _processFinalCommand(sessionId, _currentTranscript.value);
            } else {
              _handleNoSpeechOrTimeout(sessionId);
            }
          }
        }
      },
    );

    if (_isDisposed || sessionId != _activeSessionId) return;

    if (!isAvailable) {
      _stateNotifier.value = VoiceInteractionState.error;
      const errorMsg =
          'Microphone permission is required or speech recognition is unavailable on this device.';
      _statusMessage.value = errorMsg;
      await _speakGuardedResponse(sessionId, errorMsg);
      return;
    }

    // 5. Begin microphone listening
    _stateNotifier.value = VoiceInteractionState.listening;
    _statusMessage.value = 'Listening... Speak a command.';

    final started = await _sttService.startListening(
      context: SpeechRecognitionContext.generalCommand,
      onResult: (recognizedWords, isFinal) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _handleRecognitionResult(sessionId, recognizedWords, isFinal);
      },
      onStatus: (status) {
        if (_isDisposed || sessionId != _activeSessionId) return;
      },
      onError: (error) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _handleSttError(sessionId, error.errorMsg, error.permanent);
      },
    );

    if (!started && sessionId == _activeSessionId && !_isDisposed) {
      _stateNotifier.value = VoiceInteractionState.error;
      const errorMsg = 'Failed to activate microphone. Please try again.';
      _statusMessage.value = errorMsg;
      await _speakGuardedResponse(sessionId, errorMsg);
    }
  }

  /// Handles incoming partial and final recognition results.
  void _handleRecognitionResult(
    int sessionId,
    String recognizedWords,
    bool isFinal,
  ) {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _currentTranscript.value = recognizedWords;
    _isFinalTranscript.value = isFinal;

    if (isFinal) {
      if (_hasProcessedFinalResult) return;
      _hasProcessedFinalResult = true;
      _processFinalCommand(sessionId, recognizedWords);
    }
  }

  /// Evaluates and executes the final command transcript.
  Future<void> _processFinalCommand(int sessionId, String transcript) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = VoiceInteractionState.processing;
    _statusMessage.value = 'Processing command...';

    // Ensure STT is halted before speaking response
    await _sttService.stopListening();

    final command = _commandService.parse(transcript);
    _lastCommand.value = command;

    if (_isDisposed || sessionId != _activeSessionId) return;

    switch (command.type) {
      case VoiceCommandType.cancel:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = 'Interaction cancelled.';
        await _speakGuardedResponse(sessionId, 'Cancelled.');
        break;

      case VoiceCommandType.help:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = 'Opening Help & Instructions.';
        _speakGuardedResponse(sessionId, command.spokenFeedback);
        if (!_isDisposed) onOpenHelp?.call();
        break;

      case VoiceCommandType.repeatInstructions:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = 'Repeating instructions.';
        await _speakGuardedResponse(
          sessionId,
          'VoiceBridge communication assistant. You can say send SMS, send email, or help. '
          'Voice commands are active, but message composition is not yet enabled.',
        );
        break;

      case VoiceCommandType.sms:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = command.spokenFeedback;
        _speakGuardedResponse(sessionId, command.spokenFeedback);
        if (!_isDisposed) onOpenSmsRecipientSelection?.call();
        break;

      case VoiceCommandType.email:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = command.spokenFeedback;
        _speakGuardedResponse(sessionId, command.spokenFeedback);
        if (!_isDisposed) onOpenEmailRecipientSelection?.call();
        break;

      case VoiceCommandType.unknown:
        _stateNotifier.value = VoiceInteractionState.idle;
        _statusMessage.value = command.spokenFeedback;
        await _speakGuardedResponse(sessionId, command.spokenFeedback);
        break;
    }
  }

  /// Handles timeout or empty recognition gracefully.
  Future<void> _handleNoSpeechOrTimeout(int sessionId) async {
    if (_isDisposed ||
        sessionId != _activeSessionId ||
        _hasProcessedFinalResult) {
      return;
    }
    _hasProcessedFinalResult = true;

    _stateNotifier.value = VoiceInteractionState.idle;
    const msg = 'No speech detected. Tap Start speaking to try again.';
    _statusMessage.value = msg;
    await _speakGuardedResponse(sessionId, msg);
  }

  /// Handles STT hardware and system errors.
  Future<void> _handleSttError(
    int sessionId,
    String errorMsg,
    bool permanent,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _sttService.stopListening();
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = VoiceInteractionState.error;

    String spokenFeedback;
    String displayStatus;

    if (errorMsg.contains('error_no_match') || errorMsg.contains('no_speech')) {
      displayStatus = 'No speech recognized. Please try again.';
      spokenFeedback =
          'Sorry, I could not hear anything. Tap Start speaking to try again.';
    } else if (errorMsg.contains('error_permission')) {
      displayStatus = 'Microphone permission denied. Enable microphone access in Android settings.';
      spokenFeedback = 'Microphone permission is required. Please enable microphone access in Android settings.';
    } else if (errorMsg.contains('error_network')) {
      displayStatus = 'Network error during speech recognition.';
      spokenFeedback = 'Speech recognition network error. Please check your internet connection.';
    } else {
      displayStatus = 'Speech recognition error ($errorMsg).';
      spokenFeedback = 'Speech recognition error. Please try again.';
    }

    _statusMessage.value = displayStatus;
    await _speakGuardedResponse(sessionId, spokenFeedback);
  }

  /// Speaks response only if the session is still active.
  Future<void> _speakGuardedResponse(int sessionId, String text) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = VoiceInteractionState.speaking;
    await _ttsService.speak(text);

    if (!_isDisposed && sessionId == _activeSessionId) {
      _stateNotifier.value = VoiceInteractionState.idle;
    }
  }

  /// Explicitly halts speech listening while delivering final recognition.
  Future<void> stopListening() async {
    if (_isDisposed) return;
    if (_stateNotifier.value == VoiceInteractionState.listening) {
      await _sttService.stopListening();
    }
  }

  /// Cancels the voice session immediately, discarding active input.
  Future<void> cancelSession() async {
    if (_isDisposed) return;

    _activeSessionId++;
    _hasProcessedFinalResult = true;

    await _sttService.cancelListening();
    await _ttsService.stop();

    if (_isDisposed) return;
    _stateNotifier.value = VoiceInteractionState.idle;
    _statusMessage.value = 'Interaction cancelled.';
    _currentTranscript.value = '';
    _isFinalTranscript.value = false;
  }

  /// Ensures microphone and audio output cease when app is backgrounded.
  void handleAppBackgrounded() {
    cancelSession();
  }

  /// Disposes controller notifiers cleanly and prevents late notifications.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _activeSessionId++;
    _sttService.cancelListening();
    _ttsService.stop();
    _stateNotifier.dispose();
    _currentTranscript.dispose();
    _isFinalTranscript.dispose();
    _statusMessage.dispose();
    _lastCommand.dispose();
  }
}
