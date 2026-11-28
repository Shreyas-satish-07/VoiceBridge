import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/communication/models/email_draft.dart';
import 'package:voicebridge/features/communication/services/email_service.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';

/// Workflow states for voice-guided and manual Email composition.
enum EmailCompositionState {
  idle,
  askingSubject,
  listeningForSubject,
  askingBody,
  listeningForBody,
  reviewingDraft,
  confirmingEmail,
  listeningForConfirmation,
  openingComposer,
  composerOpened,
  cancelled,
  error,
}

/// Controller orchestrating accessible voice-based Email composition,
/// subject and body dictation, appending, correction, read-back, and Android Email intent dispatch.
class EmailCompositionController {
  final ConfirmedRecipient initialRecipient;
  final EmailService _emailService;
  final SttService _sttService;
  final TtsService _ttsService;
  final VoidCallback? onChangeRecipient;

  // Session guard and lifecycle flags
  int _activeSessionId = 0;
  bool _hasProcessedFinalResult = false;
  bool _isDisposed = false;
  bool _isOpeningComposer = false;
  bool _isAppendingBody = false;
  bool _isDictatingSpecificField = false;
  int _unsuccessfulSpeechAttempts = 0;
  static const int _maxRetries = 2;

  // Observable State Notifiers
  late final ValueNotifier<EmailDraft> _draftNotifier;
  final ValueNotifier<EmailCompositionState> _stateNotifier =
      ValueNotifier<EmailCompositionState>(EmailCompositionState.idle);
  final ValueNotifier<String> _currentTranscript = ValueNotifier<String>('');
  final ValueNotifier<bool> _isListeningNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _statusMessageNotifier = ValueNotifier<String>(
    '',
  );
  final ValueNotifier<String?> _errorMessageNotifier = ValueNotifier<String?>(
    null,
  );

  EmailCompositionController({
    required this.initialRecipient,
    EmailService? emailService,
    SttService? sttService,
    TtsService? ttsService,
    this.onChangeRecipient,
    String initialSubject = '',
    String initialBody = '',
  }) : _emailService = emailService ?? EmailService.instance,
       _sttService = sttService ?? SttService.instance,
       _ttsService = ttsService ?? TtsService.instance {
    _draftNotifier = ValueNotifier<EmailDraft>(
      EmailDraft(
        recipient: initialRecipient,
        subject: initialSubject,
        body: initialBody,
      ),
    );
  }

  // Observable getters
  ValueListenable<EmailDraft> get draftNotifier => _draftNotifier;
  ValueListenable<EmailCompositionState> get stateNotifier => _stateNotifier;
  ValueListenable<String> get currentTranscript => _currentTranscript;
  ValueListenable<bool> get isListeningNotifier => _isListeningNotifier;
  ValueListenable<String> get statusMessageNotifier => _statusMessageNotifier;
  ValueListenable<String?> get errorMessageNotifier => _errorMessageNotifier;

  EmailCompositionState get currentState => _stateNotifier.value;
  EmailDraft get currentDraft => _draftNotifier.value;
  bool get isListening => _isListeningNotifier.value;
  bool get hasNonEmptyDraft => _draftNotifier.value.hasContent;

  /// Starts the end-to-end Email composition workflow.
  ///
  /// Prompts for subject first, then proceeds automatically to body dictation.
  Future<void> startComposition() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;
    _isAppendingBody = false;
    _isDictatingSpecificField = false;

    await _askSubject(sessionId);
  }

  /// Prompts for email subject and starts speech recognition.
  Future<void> _askSubject(int sessionId) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = EmailCompositionState.askingSubject;
    const prompt = 'What is the subject of your email?';
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForSubject(sessionId);
  }

  /// Initiates speech recognition for email subject.
  Future<void> _startListeningForSubject(int sessionId) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningWithConfig(
      sessionId: sessionId,
      targetState: EmailCompositionState.listeningForSubject,
      context: SpeechRecognitionContext.emailSubject,
      statusText: 'Listening... Speak your email subject.',
      onRecognized: (transcript) => _onSubjectDictated(sessionId, transcript),
      onTimeoutOrNoSpeech: () => _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForSubject(sessionId),
      ),
    );
  }

  /// Handles completed subject speech recognition.
  Future<void> _onSubjectDictated(int sessionId, String transcript) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim();
    if (clean.isEmpty) {
      await _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForSubject(sessionId),
      );
      return;
    }

    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    // Check if the user opted to skip subject
    final isSkip =
        clean.toLowerCase() == 'skip' ||
        clean.toLowerCase() == 'no subject' ||
        clean.toLowerCase() == 'none';

    _draftNotifier.value = _draftNotifier.value.copyWith(
      subject: isSkip ? '' : clean,
      isConfirmed: false,
    );

    // If solely redictating the subject, return straight to review
    if (_isDictatingSpecificField) {
      _isDictatingSpecificField = false;
      await enterReviewState();
    } else {
      // Natural sequential flow: proceed to body
      await _askBody(sessionId);
    }
  }

  /// Prompts for email body content and starts speech recognition.
  Future<void> _askBody(int sessionId) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = EmailCompositionState.askingBody;
    final prompt = _isAppendingBody
        ? 'Continue speaking to add to your email body.'
        : 'What would you like to say in your email?';
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForBody(sessionId);
  }

  /// Initiates speech recognition for email body.
  Future<void> _startListeningForBody(int sessionId) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningWithConfig(
      sessionId: sessionId,
      targetState: EmailCompositionState.listeningForBody,
      context: SpeechRecognitionContext.emailBody,
      statusText: _isAppendingBody
          ? 'Listening... Speak additional email body content.'
          : 'Listening... Speak your email body.',
      onRecognized: (transcript) => _onBodyDictated(sessionId, transcript),
      onTimeoutOrNoSpeech: () => _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForBody(sessionId),
      ),
    );
  }

  /// Handles completed body speech recognition.
  Future<void> _onBodyDictated(int sessionId, String transcript) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim();
    if (clean.isEmpty) {
      await _handleNoSpeechOrTimeout(
        sessionId,
        () => _startListeningForBody(sessionId),
      );
      return;
    }

    if (_isFinishCue(clean)) {
      await enterReviewState();
      return;
    }

    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    if (_isAppendingBody) {
      _draftNotifier.value = _draftNotifier.value.appendBody(clean);
    } else {
      _draftNotifier.value = _draftNotifier.value.copyWith(
        body: clean,
        isConfirmed: false,
      );
    }

    _isAppendingBody = false;
    _isDictatingSpecificField = false;
    await enterReviewState();
  }

  /// Enters the review state after subject/body capture.
  Future<void> enterReviewState() async {
    if (_isDisposed) return;
    ++_activeSessionId;

    _stateNotifier.value = EmailCompositionState.reviewingDraft;
    _currentTranscript.value = '';

    const reviewMsg =
        'Email draft ready. You can continue dictating, edit fields, or confirm.';
    _statusMessageNotifier.value = reviewMsg;

    await _ttsService.speak(reviewMsg);
  }

  /// Dictates or re-dictates solely the email subject line.
  Future<void> dictateSubject() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;
    _isDictatingSpecificField = true;

    await _askSubject(sessionId);
  }

  /// Dictates or replaces the email message body.
  Future<void> dictateBody() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;
    _isAppendingBody = false;
    _isDictatingSpecificField = true;

    await _askBody(sessionId);
  }

  /// Continues dictating, appending newly spoken content to the existing email body.
  Future<void> continueDictatingBody() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;
    _isAppendingBody = true;
    _isDictatingSpecificField = true;

    await _askBody(sessionId);
  }

  /// Manually updates the subject from a text field.
  void updateSubjectManually(String newSubject) {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      subject: newSubject,
      isConfirmed: false,
    );
  }

  /// Manually updates the body from a text field.
  void updateBodyManually(String newBody) {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      body: newBody,
      isConfirmed: false,
    );
  }

  /// Updates the recipient (e.g. after choosing a different contact).
  void updateRecipient(ConfirmedRecipient newRecipient) {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      recipient: newRecipient,
      isConfirmed: false,
    );
  }

  /// Reads the complete current email draft aloud to the user.
  Future<void> readEmailAloud() async {
    if (_isDisposed) return;
    final draft = _draftNotifier.value;
    final spokenRecipient = draft.recipient.presentationName;
    final spokenSubj = draft.hasSubject ? draft.subject : 'No subject';
    final spokenBody = draft.hasBody ? draft.body : 'Empty body';

    final text =
        'Email to $spokenRecipient. Subject: $spokenSubj. Body: $spokenBody.';
    _statusMessageNotifier.value = 'Reading email draft aloud...';
    await _ttsService.speak(text);
  }

  /// Initiates explicit final review of recipient, subject, and body.
  Future<void> initiateFinalReview() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;

    final draft = _draftNotifier.value;
    if (!draft.hasBody) {
      const warning =
          'Your email has no body. Please dictate your message first.';
      _statusMessageNotifier.value = warning;
      await _ttsService.speak(warning);
      return;
    }

    _stateNotifier.value = EmailCompositionState.confirmingEmail;
    final reviewPrompt = draft.spokenReviewPrompt();
    _statusMessageNotifier.value = reviewPrompt;

    await _ttsService.speakAndWait(reviewPrompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningWithConfig(
      sessionId: sessionId,
      targetState: EmailCompositionState.listeningForConfirmation,
      context: SpeechRecognitionContext.confirmation,
      statusText:
          'Listening for confirmation (say confirm, edit, or cancel)...',
      onRecognized: (transcript) =>
          _onConfirmationRecognized(sessionId, transcript),
      onTimeoutOrNoSpeech: () =>
          _handleNoSpeechOrTimeout(sessionId, () => initiateFinalReview()),
    );
  }

  /// Handles speech input during explicit final review.
  Future<void> _onConfirmationRecognized(
    int sessionId,
    String transcript,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim().toLowerCase();

    // 1. Positive Confirmation
    if (_isConfirmationCommand(clean)) {
      _draftNotifier.value = _draftNotifier.value.copyWith(isConfirmed: true);
      await openEmailComposer();
      return;
    }

    // 2. Edit request
    if (_isEditCommand(clean)) {
      await enterReviewState();
      return;
    }

    // 3. Cancellation
    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    // Ambiguous confirmation
    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback: 'Response not recognized. Say confirm to open your email application, edit to make changes, or cancel.',
      onRetry: () => initiateFinalReview(),
    );
  }

  /// Opens the real Android email client with all confirmed fields pre-populated.
  Future<void> openEmailComposer() async {
    if (_isDisposed || _isOpeningComposer) return;
    _isOpeningComposer = true;
    _activeSessionId++;

    final draft = _draftNotifier.value;
    _stateNotifier.value = EmailCompositionState.openingComposer;
    _statusMessageNotifier.value = 'Opening email application...';

    await _sttService.cancelListening();
    await _ttsService.stop();
    _isListeningNotifier.value = false;

    try {
      final result = await _emailService.openEmailComposer(
        email: draft.recipient.destination,
        subject: draft.subject,
        body: draft.body,
      );

      if (_isDisposed) return;

      if (result.isSuccess) {
        _stateNotifier.value = EmailCompositionState.composerOpened;
        _statusMessageNotifier.value = result.statusMessage;
        _errorMessageNotifier.value = null;
        await _ttsService.speak(result.statusMessage);
      } else {
        _stateNotifier.value = EmailCompositionState.error;
        _errorMessageNotifier.value = result.statusMessage;
        _statusMessageNotifier.value = result.statusMessage;
        await _ttsService.speak(result.statusMessage);
      }
    } finally {
      _isOpeningComposer = false;
    }
  }

  /// Clears the draft subject and body after user confirmation.
  void clearDraft() {
    if (_isDisposed) return;
    _draftNotifier.value = _draftNotifier.value.copyWith(
      subject: '',
      body: '',
      isConfirmed: false,
    );
    const msg = 'Email draft cleared.';
    _statusMessageNotifier.value = msg;
    _ttsService.speak(msg);
  }

  /// Cancels the email composition workflow.
  Future<void> cancelWorkflow() async {
    if (_isDisposed) return;
    ++_activeSessionId;

    await _sttService.stopListening();
    await _ttsService.stop();

    _stateNotifier.value = EmailCompositionState.cancelled;
    const msg = 'Email composition cancelled.';
    _statusMessageNotifier.value = msg;
    await _ttsService.speak(msg);
  }

  // --- Helper Methods ---

  Future<void> _startListeningWithConfig({
    required int sessionId,
    required EmailCompositionState targetState,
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

    final config = SpeechRecognitionConfig.forContext(context);

    try {
      final started = await _sttService.startListening(
        context: context,
        listenFor: config.listenFor,
        pauseFor: config.pauseFor,
        onResult: (words, isFinal) {
          if (_isDisposed || sessionId != _activeSessionId) return;
          _currentTranscript.value = words;

          if (isFinal && !_hasProcessedFinalResult) {
            _hasProcessedFinalResult = true;
            _isListeningNotifier.value = false;
            _unsuccessfulSpeechAttempts = 0;
            onRecognized(words);
          }
        },
        onStatus: (status) {
          if (_isDisposed || sessionId != _activeSessionId) return;
          if (status == 'done' || status == 'notListening') {
            _isListeningNotifier.value = false;
            if (!_hasProcessedFinalResult) {
              _hasProcessedFinalResult = true;
              final currentWords = _currentTranscript.value.trim();
              if (currentWords.isNotEmpty) {
                _unsuccessfulSpeechAttempts = 0;
                onRecognized(currentWords);
              } else {
                onTimeoutOrNoSpeech();
              }
            }
          }
        },
        onError: (SpeechRecognitionError error) {
          if (_isDisposed || sessionId != _activeSessionId) return;
          _isListeningNotifier.value = false;
          debugPrint('EmailComposition STT Error: ${error.errorMsg}');
          if (!_hasProcessedFinalResult) {
            _hasProcessedFinalResult = true;
            final currentWords = _currentTranscript.value.trim();
            if (currentWords.isNotEmpty) {
              _unsuccessfulSpeechAttempts = 0;
              onRecognized(currentWords);
            } else {
              onTimeoutOrNoSpeech();
            }
          }
        },
      );

      if (!started && mounted) {
        _isListeningNotifier.value = false;
        onTimeoutOrNoSpeech();
      }
    } catch (e) {
      debugPrint('EmailComposition startListening error: $e');
      if (mounted) {
        _isListeningNotifier.value = false;
        onTimeoutOrNoSpeech();
      }
    }
  }

  Future<void> _handleNoSpeechOrTimeout(
    int sessionId,
    VoidCallback onRetry,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _unsuccessfulSpeechAttempts++;
    if (_unsuccessfulSpeechAttempts > _maxRetries) {
      _stateNotifier.value = EmailCompositionState.reviewingDraft;
      const help =
          'Speech was not detected. You can type directly in the fields or tap the microphone to try again.';
      _statusMessageNotifier.value = help;
      await _ttsService.speak(help);
      return;
    }

    const retryPrompt =
        'I did not hear anything. Please speak clearly, or tap below.';
    _statusMessageNotifier.value = retryPrompt;
    await _ttsService.speak(retryPrompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    onRetry();
  }

  Future<void> _handleUnrecognizedChoice({
    required int sessionId,
    required String feedback,
    required VoidCallback onRetry,
  }) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _unsuccessfulSpeechAttempts++;
    _statusMessageNotifier.value = feedback;
    await _ttsService.speak(feedback);
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (_unsuccessfulSpeechAttempts > _maxRetries) {
      await enterReviewState();
    } else {
      onRetry();
    }
  }

  bool _isConfirmationCommand(String text) {
    return text.contains('confirm') ||
        text.contains('send') ||
        text.contains('yes') ||
        text.contains('open') ||
        text.contains('proceed') ||
        text.contains('okay') ||
        text.contains('correct');
  }

  bool _isEditCommand(String text) {
    return text.contains('edit') ||
        text.contains('change') ||
        text.contains('modify') ||
        text.contains('subject') ||
        text.contains('body') ||
        text.contains('retry');
  }

  bool _isFinishCue(String text) {
    final lower = text.toLowerCase();
    return lower == 'done' ||
        lower == 'finished' ||
        lower == "that's all" ||
        lower == 'thats all' ||
        lower == 'ready';
  }

  bool _isCancellationCommand(String text) {
    final lower = text.toLowerCase();
    return lower.contains('cancel') ||
        lower.contains('stop') ||
        lower.contains('abort') ||
        lower.contains('never mind');
  }

  bool get mounted => !_isDisposed;

  /// Halts all activity when the screen is backgrounded or disposed.
  void handleAppBackgrounded() {
    _activeSessionId++;
    _sttService.cancelListening();
    _ttsService.stop();
    _isListeningNotifier.value = false;
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _activeSessionId++;
    _sttService.cancelListening();
    _ttsService.stop();
    _isListeningNotifier.value = false;
    _stateNotifier.dispose();
    _draftNotifier.dispose();
    _currentTranscript.dispose();
    _isListeningNotifier.dispose();
    _statusMessageNotifier.dispose();
    _errorMessageNotifier.dispose();
  }
}
