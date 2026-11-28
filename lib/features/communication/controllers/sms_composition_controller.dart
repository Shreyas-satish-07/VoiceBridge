import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/communication/models/sms_draft.dart';
import 'package:voicebridge/features/communication/services/sms_service.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';

/// Workflow states for voice-guided and manual SMS message composition.
enum SmsCompositionState {
  idle,
  askingMessage,
  listeningForMessage,
  reviewingDraft,
  confirmingSms,
  listeningForConfirmation,
  openingComposer,
  composerOpened,
  cancelled,
  error,
}

/// Controller orchestrating accessible voice-based SMS composition,
/// dictation, appending, correction, read-back, and Android SMS intent dispatch.
class SmsCompositionController {
  final ConfirmedRecipient initialRecipient;
  final SmsService _smsService;
  final SttService _sttService;
  final TtsService _ttsService;
  final VoidCallback? onChangeRecipient;

  // Session guard and lifecycle flags
  int _activeSessionId = 0;
  bool _hasProcessedFinalResult = false;
  bool _isDisposed = false;
  bool _isOpeningComposer = false;
  bool _isAppending = false;
  int _unsuccessfulSpeechAttempts = 0;
  static const int _maxRetries = 2;

  // Observable State Notifiers
  late final ValueNotifier<SmsDraft> _draftNotifier;
  final ValueNotifier<SmsCompositionState> _stateNotifier =
      ValueNotifier<SmsCompositionState>(SmsCompositionState.idle);
  final ValueNotifier<String> _currentTranscript = ValueNotifier<String>('');
  final ValueNotifier<bool> _isListeningNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _statusMessageNotifier = ValueNotifier<String>(
    '',
  );
  final ValueNotifier<String?> _errorMessageNotifier = ValueNotifier<String?>(
    null,
  );

  SmsCompositionController({
    required this.initialRecipient,
    SmsService? smsService,
    SttService? sttService,
    TtsService? ttsService,
    this.onChangeRecipient,
    String initialMessage = '',
  }) : _smsService = smsService ?? SmsService.instance,
       _sttService = sttService ?? SttService.instance,
       _ttsService = ttsService ?? TtsService.instance {
    _draftNotifier = ValueNotifier<SmsDraft>(
      SmsDraft(recipient: initialRecipient, message: initialMessage),
    );
  }

  // Observable getters
  ValueListenable<SmsDraft> get draftNotifier => _draftNotifier;
  ValueListenable<SmsCompositionState> get stateNotifier => _stateNotifier;
  ValueListenable<String> get currentTranscript => _currentTranscript;
  ValueListenable<bool> get isListeningNotifier => _isListeningNotifier;
  ValueListenable<String> get statusMessageNotifier => _statusMessageNotifier;
  ValueListenable<String?> get errorMessageNotifier => _errorMessageNotifier;

  SmsCompositionState get currentState => _stateNotifier.value;
  SmsDraft get currentDraft => _draftNotifier.value;
  bool get isListening => _isListeningNotifier.value;
  bool get hasNonEmptyDraft => _draftNotifier.value.hasContent;

  /// Starts the SMS message composition workflow.
  ///
  /// Prompts: "What would you like to say?", waits for TTS completion,
  /// then activates speech recognition.
  Future<void> startComposition() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;
    _isAppending = false;

    _stateNotifier.value = SmsCompositionState.askingMessage;
    const prompt = 'What would you like to say?';
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForMessage(sessionId);
  }

  /// Initiates speech recognition for message dictation.
  Future<void> _startListeningForMessage(int sessionId) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningWithConfig(
      sessionId: sessionId,
      targetState: SmsCompositionState.listeningForMessage,
      context: SpeechRecognitionContext.smsMessage,
      statusText: _isAppending
          ? 'Listening... Speak additional message content.'
          : 'Listening... Speak your SMS message.',
      onRecognized: (transcript) => _onMessageDictated(sessionId, transcript),
      onTimeoutOrNoSpeech: () => _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForMessage(sessionId),
      ),
    );
  }

  /// Handles completed message dictation.
  Future<void> _onMessageDictated(int sessionId, String transcript) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim();
    if (clean.isEmpty) {
      await _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForMessage(sessionId),
      );
      return;
    }

    // Check if the user solely spoke a finish/done cue
    if (_isFinishCue(clean)) {
      await enterReviewState();
      return;
    }

    // Check if the user solely spoke a cancel command
    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    // Append or replace draft message content
    if (_isAppending) {
      _draftNotifier.value = _draftNotifier.value.append(clean);
    } else {
      _draftNotifier.value = _draftNotifier.value.copyWith(
        message: clean,
        isConfirmed: false,
      );
    }

    _isAppending = false;
    await enterReviewState();
  }

  /// Enters the review state after message capture.
  Future<void> enterReviewState() async {
    if (_isDisposed) return;
    ++_activeSessionId;

    _stateNotifier.value = SmsCompositionState.reviewingDraft;
    _currentTranscript.value = '';

    const reviewMsg =
        'Message captured. You can continue dictating, edit, or confirm.';
    _statusMessageNotifier.value = reviewMsg;

    await _ttsService.speak(reviewMsg);
  }

  /// Continues dictating, appending newly spoken content to the existing draft.
  Future<void> continueDictating() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _isAppending = true;

    _stateNotifier.value = SmsCompositionState.askingMessage;
    const prompt = 'Listening. Continue your message.';
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForMessage(sessionId);
  }

  /// Discards the current message text and prompts for fresh dictation.
  Future<void> startOverDictation() async {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      message: '',
      isConfirmed: false,
    );
    await startComposition();
  }

  /// Updates message content through manual typing or accessibility edit controls.
  void updateMessageManually(String newText) {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      message: newText,
      isConfirmed: false,
    );
  }

  /// Updates the recipient while preserving the drafted message content.
  void updateRecipient(ConfirmedRecipient newRecipient) {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      recipient: newRecipient,
      isConfirmed: false,
    );
  }

  /// Reads the entire current message draft aloud using TTS.
  Future<void> readMessageAloud() async {
    if (_isDisposed) return;
    ++_activeSessionId;

    await _sttService.stopListening();
    _isListeningNotifier.value = false;

    final draft = _draftNotifier.value;
    if (!draft.hasContent) {
      const emptyMsg = 'Your message draft is currently empty.';
      _statusMessageNotifier.value = emptyMsg;
      await _ttsService.speak(emptyMsg);
      return;
    }

    final readText = 'Your message is: "${draft.message.trim()}".';
    _statusMessageNotifier.value = readText;
    await _ttsService.speakAndWait(readText);
  }

  /// Initiates explicit final confirmation read-back before composer launch.
  ///
  /// Conforms to requirement:
  /// "You are preparing an SMS to {name}, phone number {read number}. Your message is {message}. Say confirm to open your messaging application, edit to make changes, or cancel."
  Future<void> initiateFinalReview() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;

    final draft = _draftNotifier.value;
    if (!draft.hasContent) {
      _errorMessageNotifier.value =
          'Cannot review an empty message. Please dictate your message first.';
      await _ttsService.speak(
        'Your message is empty. Please dictate your message first.',
      );
      return;
    }

    _stateNotifier.value = SmsCompositionState.confirmingSms;
    final prompt = draft.spokenReviewPrompt();
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningWithConfig(
      sessionId: sessionId,
      targetState: SmsCompositionState.listeningForConfirmation,
      context: SpeechRecognitionContext.confirmation,
      statusText: 'Listening for confirmation (say Confirm, Continue, Edit, or Cancel)...',
      onRecognized: (transcript) =>
          _onConfirmationRecognized(sessionId, transcript),
      onTimeoutOrNoSpeech: () =>
          _handleNoSpeechOrTimeout(sessionId, () => initiateFinalReview()),
    );
  }

  /// Evaluates speech input during the confirmation/review state.
  Future<void> _onConfirmationRecognized(
    int sessionId,
    String transcript,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim().toLowerCase();

    // 1. Confirm / Open Composer
    if (_isConfirmCommand(clean)) {
      await openSmsComposer();
      return;
    }

    // 2. Continue Dictating / Append
    if (clean.contains('continue') ||
        clean.contains('add more') ||
        clean.contains('append')) {
      await continueDictating();
      return;
    }

    // 3. Read Aloud
    if (clean.contains('read') ||
        clean.contains('listen') ||
        clean.contains('repeat')) {
      await readMessageAloud();
      return;
    }

    // 4. Edit / Replace
    if (clean.contains('replace') || clean.contains('start over')) {
      await startOverDictation();
      return;
    }

    if (clean.contains('edit')) {
      await enterReviewState();
      return;
    }

    // 5. Change Recipient
    if (clean.contains('change recipient') || clean.contains('contact')) {
      if (onChangeRecipient != null) {
        onChangeRecipient!();
      }
      return;
    }

    // 6. Cancellation
    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    // Ambiguous response
    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback: 'Say confirm to open messaging, continue to add more, edit to make changes, or cancel.',
      onRetry: () => initiateFinalReview(),
    );
  }

  /// Opens the real Android SMS composer after explicit confirmation.
  Future<void> openSmsComposer() async {
    if (_isDisposed) return;
    if (_isOpeningComposer ||
        _stateNotifier.value == SmsCompositionState.composerOpened) {
      return;
    }
    _isOpeningComposer = true;
    final int sessionId = ++_activeSessionId;

    await _sttService.stopListening();
    await _ttsService.stop();
    _isListeningNotifier.value = false;

    final draft = _draftNotifier.value;
    if (!draft.hasContent) {
      _isOpeningComposer = false;
      _errorMessageNotifier.value =
          'Cannot open composer with an empty message.';
      await _ttsService.speak(
        'Your message is empty. Please dictate your message first.',
      );
      return;
    }

    _stateNotifier.value = SmsCompositionState.openingComposer;
    _statusMessageNotifier.value = 'Opening messaging application...';

    final result = await _smsService.openSmsComposer(
      phoneNumber: draft.recipient.destination,
      message: draft.message,
    );

    _isOpeningComposer = false;
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (result.isSuccess) {
      _draftNotifier.value = _draftNotifier.value.copyWith(isConfirmed: true);
      _stateNotifier.value = SmsCompositionState.composerOpened;
      _statusMessageNotifier.value = result.statusMessage;
      await _ttsService.speak(result.statusMessage);
    } else {
      _stateNotifier.value = SmsCompositionState.error;
      _errorMessageNotifier.value = result.statusMessage;
      _statusMessageNotifier.value = result.statusMessage;
      await _ttsService.speak(result.statusMessage);
    }
  }

  /// Clears the message draft after user confirmation.
  void clearDraft() {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      message: '',
      isConfirmed: false,
    );
    _statusMessageNotifier.value = 'Message draft cleared.';
    _ttsService.speak('Message draft cleared.');
  }

  /// Manually starts a microphone listening session for the current stage.
  Future<void> startManualListening() async {
    if (_isDisposed) return;
    _unsuccessfulSpeechAttempts = 0;

    switch (_stateNotifier.value) {
      case SmsCompositionState.idle:
      case SmsCompositionState.askingMessage:
      case SmsCompositionState.listeningForMessage:
        await startComposition();
        break;
      case SmsCompositionState.reviewingDraft:
        await continueDictating();
        break;
      case SmsCompositionState.confirmingSms:
      case SmsCompositionState.listeningForConfirmation:
        await initiateFinalReview();
        break;
      default:
        await startComposition();
        break;
    }
  }

  /// Manually halts active microphone capture.
  Future<void> stopListening() async {
    if (_isDisposed) return;
    await _sttService.stopListening();
    _isListeningNotifier.value = false;
  }

  /// Safely cancels the SMS composition workflow.
  Future<void> cancelWorkflow() async {
    if (_isDisposed) return;
    _activeSessionId++;

    await _sttService.cancelListening();
    await _ttsService.stop();

    _isListeningNotifier.value = false;
    _stateNotifier.value = SmsCompositionState.cancelled;
    _statusMessageNotifier.value = 'SMS composition cancelled.';
    _currentTranscript.value = '';

    await _ttsService.speak('SMS composition cancelled.');
  }

  /// Halts all activity when the application is backgrounded.
  void handleAppBackgrounded() {
    _activeSessionId++;
    _sttService.cancelListening();
    _ttsService.stop();
    _isListeningNotifier.value = false;
  }

  /// Disposes controller notifiers cleanly and safely.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _activeSessionId++;

    _sttService.cancelListening();
    _ttsService.stop();

    _draftNotifier.dispose();
    _stateNotifier.dispose();
    _currentTranscript.dispose();
    _isListeningNotifier.dispose();
    _statusMessageNotifier.dispose();
    _errorMessageNotifier.dispose();
  }

  // --- Internal Recognition Helper ---

  Future<void> _startListeningWithConfig({
    required int sessionId,
    required SmsCompositionState targetState,
    required SpeechRecognitionContext context,
    required String statusText,
    required Function(String transcript) onRecognized,
    required VoidCallback onTimeoutOrNoSpeech,
  }) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _hasProcessedFinalResult = false;
    _stateNotifier.value = targetState;
    _isListeningNotifier.value = true;
    _currentTranscript.value = '';
    _statusMessageNotifier.value = statusText;

    final available = await _sttService.initialize(
      onError: (error) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _isListeningNotifier.value = false;
      },
      onStatus: (status) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        if (status == 'notListening') {
          _isListeningNotifier.value = false;
        } else if (status == 'done') {
          _isListeningNotifier.value = false;
          if (!_hasProcessedFinalResult) {
            final transcript = _currentTranscript.value.trim();
            if (transcript.isNotEmpty) {
              _hasProcessedFinalResult = true;
              _unsuccessfulSpeechAttempts = 0;
              onRecognized(transcript);
            } else {
              onTimeoutOrNoSpeech();
            }
          }
        }
      },
    );

    if (_isDisposed || sessionId != _activeSessionId || !available) {
      _isListeningNotifier.value = false;
      return;
    }

    await _sttService.startListening(
      context: context,
      onResult: (words, isFinal) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _currentTranscript.value = words;
        if (isFinal) {
          if (_hasProcessedFinalResult) return;
          _hasProcessedFinalResult = true;
          _isListeningNotifier.value = false;
          _unsuccessfulSpeechAttempts = 0;
          onRecognized(words);
        }
      },
      onStatus: (_) {},
      onError: (err) {
        if (_isDisposed || sessionId != _activeSessionId) return;
        _isListeningNotifier.value = false;
      },
    );
  }

  Future<void> _handleNoSpeechOrTimeout(
    int sessionId,
    VoidCallback onRetry,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _unsuccessfulSpeechAttempts++;
    if (_unsuccessfulSpeechAttempts > _maxRetries) {
      _isListeningNotifier.value = false;
      const limitMsg =
          'No speech detected. Tap Start speaking to try again or use the buttons below.';
      _statusMessageNotifier.value = limitMsg;
      await _ttsService.speak(limitMsg);
      return;
    }

    const retryMsg = 'I did not hear anything. Please try again.';
    _statusMessageNotifier.value = retryMsg;
    await _ttsService.speakAndWait(retryMsg);
    if (!_isDisposed && sessionId == _activeSessionId) {
      onRetry();
    }
  }

  Future<void> _handleUnrecognizedChoice({
    required int sessionId,
    required String feedback,
    required VoidCallback onRetry,
  }) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _unsuccessfulSpeechAttempts++;
    if (_unsuccessfulSpeechAttempts > _maxRetries) {
      _statusMessageNotifier.value = feedback;
      await _ttsService.speak(feedback);
      return;
    }

    _statusMessageNotifier.value = feedback;
    await _ttsService.speakAndWait(feedback);
    if (!_isDisposed && sessionId == _activeSessionId) {
      onRetry();
    }
  }

  // --- Voice Command Evaluators ---

  static bool _isCancellationCommand(String input) {
    final clean = input.trim().toLowerCase();
    return clean == 'cancel' ||
        clean == 'stop' ||
        clean == 'never mind' ||
        clean == 'nevermind' ||
        clean == 'abort';
  }

  static bool _isFinishCue(String input) {
    final clean = input.trim().toLowerCase();
    return clean == 'done' ||
        clean == 'finish' ||
        clean == 'finished' ||
        clean == 'i am done' ||
        clean == "i'm done" ||
        clean == 'that is all' ||
        clean == "that's all" ||
        clean == 'stop dictating';
  }

  static bool _isConfirmCommand(String input) {
    final words = input.toLowerCase().split(RegExp(r'\s+'));
    return words.contains('confirm') ||
        words.contains('send') ||
        words.contains('yes') ||
        words.contains('open') ||
        words.contains('proceed') ||
        words.contains('correct') ||
        words.contains('sure');
  }
}
