import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contacts_service.dart';
import 'package:voicebridge/features/contacts/services/email_normalizer.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';

/// Explicit workflow states for voice-guided and manual recipient selection.
enum RecipientSelectionState {
  idle,
  explainingPermission,
  permissionDenied,
  askingName,
  listeningForName,
  searching,
  noMatchFound,
  selectingCandidate,
  listeningForCandidateChoice,
  selectingDestination,
  listeningForDestinationChoice,
  manualEntry,
  suggestingEmails,
  confirmingRecipient,
  listeningForConfirmation,
  confirmed,
  cancelled,
  error,
}

/// State machine and interaction controller for Milestone 5 Recipient Selection.
///
/// Coordinates speech recognition, Text-to-Speech prompt queues, deterministic
/// contact matching, candidate resolution, destination selection, and explicit confirmation.
class RecipientSelectionController {
  final CommunicationType communicationType;
  final ContactsService _contactsService;
  final SttService _sttService;
  final TtsService _ttsService;

  // Session guard and lifecycle flags
  int _activeSessionId = 0;
  bool _hasProcessedFinalResult = false;
  bool _isDisposed = false;
  int _unsuccessfulSpeechAttempts = 0;
  static const int _maxRetries = 2;

  // State Notifiers
  final ValueNotifier<RecipientSelectionState> _stateNotifier =
      ValueNotifier<RecipientSelectionState>(RecipientSelectionState.idle);
  final ValueNotifier<String> _currentTranscript = ValueNotifier<String>('');
  final ValueNotifier<bool> _isListeningNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _statusMessageNotifier = ValueNotifier<String>(
    '',
  );
  final ValueNotifier<List<ContactCandidate>> _candidatesNotifier =
      ValueNotifier<List<ContactCandidate>>([]);
  final ValueNotifier<ContactCandidate?> _selectedCandidateNotifier =
      ValueNotifier<ContactCandidate?>(null);
  final ValueNotifier<ConfirmedRecipient?> _confirmedRecipientNotifier =
      ValueNotifier<ConfirmedRecipient?>(null);
  final ValueNotifier<String?> _errorMessageNotifier = ValueNotifier<String?>(
    null,
  );
  final ValueNotifier<List<EmailSuggestion>> _emailSuggestionsNotifier =
      ValueNotifier<List<EmailSuggestion>>([]);

  String? _pendingManualEmail;

  RecipientSelectionController({
    required this.communicationType,
    ContactsService? contactsService,
    SttService? sttService,
    TtsService? ttsService,
  }) : _contactsService = contactsService ?? ContactsService.instance,
       _sttService = sttService ?? SttService.instance,
       _ttsService = ttsService ?? TtsService.instance;

  // Getters for observable UI state
  ValueListenable<RecipientSelectionState> get stateNotifier => _stateNotifier;
  ValueListenable<String> get currentTranscript => _currentTranscript;
  ValueListenable<bool> get isListeningNotifier => _isListeningNotifier;
  ValueListenable<String> get statusMessageNotifier => _statusMessageNotifier;
  ValueListenable<List<ContactCandidate>> get candidatesNotifier =>
      _candidatesNotifier;
  ValueListenable<ContactCandidate?> get selectedCandidateNotifier =>
      _selectedCandidateNotifier;
  ValueListenable<ConfirmedRecipient?> get confirmedRecipientNotifier =>
      _confirmedRecipientNotifier;
  ValueListenable<String?> get errorMessageNotifier => _errorMessageNotifier;
  ValueListenable<List<EmailSuggestion>> get emailSuggestionsNotifier =>
      _emailSuggestionsNotifier;
  String? get pendingManualEmail => _pendingManualEmail;

  RecipientSelectionState get currentState => _stateNotifier.value;
  bool get isListening => _isListeningNotifier.value;

  /// Starts the recipient selection workflow.
  ///
  /// Checks contacts permission first. If not granted, explains and requests permission.
  /// Once granted (or if already granted), prompts for the recipient name.
  Future<void> startWorkflow() async {
    if (_isDisposed) return;

    final int sessionId = ++_activeSessionId;
    _unsuccessfulSpeechAttempts = 0;
    _errorMessageNotifier.value = null;

    final hasPerm = await _contactsService.checkPermission();
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (hasPerm) {
      await askRecipientName();
    } else {
      await _explainAndRequestPermission(sessionId);
    }
  }

  /// Provides spoken and visual explanation, then requests contacts permission.
  Future<void> _explainAndRequestPermission(int sessionId) async {
    _stateNotifier.value = RecipientSelectionState.explainingPermission;
    const explanation =
        'VoiceBridge needs access to your contacts to help you find the person you want to message.';
    _statusMessageNotifier.value = explanation;

    await _ttsService.speakAndWait(explanation);
    if (_isDisposed || sessionId != _activeSessionId) return;

    final granted = await _contactsService.requestPermission();
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (granted) {
      await askRecipientName();
    } else {
      _stateNotifier.value = RecipientSelectionState.permissionDenied;
      const deniedMsg =
          'Contacts access was denied. You can enter the recipient manually, or enable permission in Settings.';
      _statusMessageNotifier.value = deniedMsg;
      await _ttsService.speak(deniedMsg);
    }
  }

  /// Opens app settings if user needs to manually grant permission.
  Future<void> openSettings() async {
    await _contactsService.openSettings();
  }

  /// Prompts the user for the recipient name and opens the microphone.
  Future<void> askRecipientName() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;

    _stateNotifier.value = RecipientSelectionState.askingName;
    _candidatesNotifier.value = [];
    _selectedCandidateNotifier.value = null;
    _currentTranscript.value = '';

    final prompt = communicationType == CommunicationType.sms
        ? 'Who would you like to message?'
        : 'Who would you like to email?';
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForState(
      sessionId: sessionId,
      targetState: RecipientSelectionState.listeningForName,
      statusText: 'Listening for recipient name...',
      onRecognized: (transcript) => _onNameRecognized(sessionId, transcript),
    );
  }

  /// Handles recognized name speech and initiates contact search.
  Future<void> _onNameRecognized(int sessionId, String transcript) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final cleanName = transcript.trim();
    if (cleanName.isEmpty) {
      await _handleNoSpeechOrTimeout(sessionId, () => askRecipientName());
      return;
    }

    // Check for explicit cancellation command
    if (_isCancellationCommand(cleanName)) {
      await cancelWorkflow();
      return;
    }

    _stateNotifier.value = RecipientSelectionState.searching;
    _statusMessageNotifier.value = 'Searching contacts for "$cleanName"...';

    final results = await _contactsService.searchContacts(
      cleanName,
      communicationType,
    );
    if (_isDisposed || sessionId != _activeSessionId) return;

    _candidatesNotifier.value = results;

    if (results.isEmpty) {
      _stateNotifier.value = RecipientSelectionState.noMatchFound;
      const noMatchMsg =
          'No matching contact found. You can try another name or enter the recipient manually.';
      _statusMessageNotifier.value = noMatchMsg;
      await _ttsService.speak(noMatchMsg);
      return;
    }

    if (results.length == 1) {
      // Exactly one matching contact
      await selectCandidate(results.first);
    } else {
      // Multiple matching candidates
      await _presentMultipleCandidates(sessionId, results);
    }
  }

  /// Presents up to 5 matching candidates with spoken numbering and starts listening for choice.
  Future<void> _presentMultipleCandidates(
    int sessionId,
    List<ContactCandidate> candidates,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = RecipientSelectionState.selectingCandidate;
    final count = candidates.length > 5 ? 5 : candidates.length;

    final buffer = StringBuffer();
    buffer.write('I found $count matching contacts. ');

    for (int i = 0; i < count; i++) {
      final numberWord = _numberToWord(i + 1);
      buffer.write('Say $numberWord for ${candidates[i].displayName}. ');
    }

    final prompt = buffer.toString().trim();
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForState(
      sessionId: sessionId,
      targetState: RecipientSelectionState.listeningForCandidateChoice,
      statusText: 'Listening for contact choice (say one, two, etc.)...',
      onRecognized: (transcript) =>
          _onCandidateChoiceRecognized(sessionId, transcript, candidates),
    );
  }

  /// Evaluates speech choice for candidate selection.
  Future<void> _onCandidateChoiceRecognized(
    int sessionId,
    String transcript,
    List<ContactCandidate> candidates,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (_isCancellationCommand(transcript)) {
      await cancelWorkflow();
      return;
    }

    // Try parsing numbered option
    final selectedIndex = _parseOptionIndex(transcript);
    final count = candidates.length > 5 ? 5 : candidates.length;

    if (selectedIndex != null && selectedIndex >= 0 && selectedIndex < count) {
      await selectCandidate(candidates[selectedIndex]);
      return;
    }

    // Try matching spoken name directly against presented candidates
    final clean = transcript.trim().toLowerCase();
    for (int i = 0; i < count; i++) {
      if (candidates[i].displayName.toLowerCase().contains(clean)) {
        await selectCandidate(candidates[i]);
        return;
      }
    }

    // Ambiguous or unrecognized choice
    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback:
          'Choice not recognized. Please say one, two, or tap the contact.',
      onRetry: () => _presentMultipleCandidates(sessionId, candidates),
    );
  }

  /// Selects a specific [candidate] and resolves phone number or email destination.
  Future<void> selectCandidate(ContactCandidate candidate) async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;

    _selectedCandidateNotifier.value = candidate;
    final destinations = candidate.destinationsFor(communicationType);

    if (destinations.isEmpty) {
      _stateNotifier.value = RecipientSelectionState.error;
      final msg = communicationType == CommunicationType.sms
          ? '${candidate.displayName} has no phone numbers saved. Please enter manually.'
          : '${candidate.displayName} has no email address saved. Please enter manually.';
      _statusMessageNotifier.value = msg;
      await _ttsService.speak(msg);
      return;
    }

    if (destinations.length == 1) {
      // Single destination: proceed directly to confirmation
      final dest = destinations.first;
      await _initiateConfirmation(
        sessionId: sessionId,
        recipient: ConfirmedRecipient(
          type: communicationType,
          displayName: candidate.displayName,
          destination: dest.value,
          label: dest.label,
          isManual: false,
        ),
      );
    } else {
      // Multiple destinations for selected contact
      await _presentMultipleDestinations(sessionId, candidate, destinations);
    }
  }

  /// Presents multiple phone numbers or emails for the selected contact.
  Future<void> _presentMultipleDestinations(
    int sessionId,
    ContactCandidate candidate,
    List<LabeledValue> destinations,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = RecipientSelectionState.selectingDestination;
    final count = destinations.length > 3 ? 3 : destinations.length;

    final buffer = StringBuffer();
    buffer.write('${candidate.displayName} has $count options. ');

    for (int i = 0; i < count; i++) {
      final numberWord = _numberToWord(i + 1);
      final label = destinations[i].label;
      if (communicationType == CommunicationType.sms) {
        final lastFour = destinations[i].value.length >= 4
            ? destinations[i].value.substring(destinations[i].value.length - 4)
            : destinations[i].value;
        final spokenLastFour = formatPhoneNumberForSpeech(lastFour);
        buffer.write('Say $numberWord for $label ending in $spokenLastFour. ');
      } else {
        buffer.write('Say $numberWord for $label. ');
      }
    }

    final prompt = buffer.toString().trim();
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForState(
      sessionId: sessionId,
      targetState: RecipientSelectionState.listeningForDestinationChoice,
      statusText: 'Listening for option choice (say one, two, etc.)...',
      onRecognized: (transcript) => _onDestinationChoiceRecognized(
        sessionId,
        transcript,
        candidate,
        destinations,
      ),
    );
  }

  /// Evaluates speech choice for destination selection.
  Future<void> _onDestinationChoiceRecognized(
    int sessionId,
    String transcript,
    ContactCandidate candidate,
    List<LabeledValue> destinations,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (_isCancellationCommand(transcript)) {
      await cancelWorkflow();
      return;
    }

    final selectedIndex = _parseOptionIndex(transcript);
    final count = destinations.length > 3 ? 3 : destinations.length;

    if (selectedIndex != null && selectedIndex >= 0 && selectedIndex < count) {
      final chosen = destinations[selectedIndex];
      await _initiateConfirmation(
        sessionId: sessionId,
        recipient: ConfirmedRecipient(
          type: communicationType,
          displayName: candidate.displayName,
          destination: chosen.value,
          label: chosen.label,
          isManual: false,
        ),
      );
      return;
    }

    // Check by label name (e.g., "mobile", "work", "home")
    final clean = transcript.trim().toLowerCase();
    for (int i = 0; i < count; i++) {
      if (destinations[i].label.toLowerCase().contains(clean)) {
        final chosen = destinations[i];
        await _initiateConfirmation(
          sessionId: sessionId,
          recipient: ConfirmedRecipient(
            type: communicationType,
            displayName: candidate.displayName,
            destination: chosen.value,
            label: chosen.label,
            isManual: false,
          ),
        );
        return;
      }
    }

    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback: 'Option not recognized. Please say one, two, or select below.',
      onRetry: () =>
          _presentMultipleDestinations(sessionId, candidate, destinations),
    );
  }

  /// Switches to manual recipient entry mode.
  void switchToManualEntry() {
    _activeSessionId++;
    _sttService.stopListening();
    _ttsService.stop();

    _stateNotifier.value = RecipientSelectionState.manualEntry;
    final prompt = communicationType == CommunicationType.sms
        ? 'Manual entry: Type or speak the phone number.'
        : 'Manual entry: Type or speak the email address.';
    _statusMessageNotifier.value = prompt;
    _ttsService.speak(prompt);
  }

  /// Submits manual recipient input after validation.
  Future<void> submitManualRecipient(String rawInput) async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;

    if (communicationType == CommunicationType.sms) {
      if (!isValidPhoneNumber(rawInput)) {
        _errorMessageNotifier.value =
            'Please enter a valid phone number (7 to 15 digits).';
        await _ttsService.speak(
          'Invalid phone number. Please enter seven to fifteen digits.',
        );
        return;
      }
      _errorMessageNotifier.value = null;
      final normalized = normalizePhoneNumber(rawInput);
      await _initiateConfirmation(
        sessionId: sessionId,
        recipient: ConfirmedRecipient(
          type: CommunicationType.sms,
          displayName: null,
          destination: normalized,
          label: 'Manual entry',
          isManual: true,
        ),
      );
    } else {
      final validation = EmailNormalizer.validate(rawInput);
      if (!validation.isValid) {
        final issue =
            validation.errorMessage ??
            'Please enter a valid email address (e.g. name@example.com).';
        _errorMessageNotifier.value = issue;
        await _ttsService.speak(
          'Invalid email address syntax: $issue. Please check and try again.',
        );
        return;
      }
      _errorMessageNotifier.value = null;
      final normalized = validation.normalizedEmail;
      _pendingManualEmail = normalized;

      // Suggest nearest saved emails if any
      final suggestions = await _contactsService.suggestNearestEmails(rawInput);
      if (_isDisposed || sessionId != _activeSessionId) return;

      if (suggestions.isNotEmpty) {
        _emailSuggestionsNotifier.value = suggestions;
        await _presentEmailSuggestions(sessionId, normalized, suggestions);
      } else {
        await _initiateConfirmation(
          sessionId: sessionId,
          recipient: ConfirmedRecipient(
            type: CommunicationType.email,
            displayName: null,
            destination: normalized,
            label: 'Manual entry',
            isManual: true,
          ),
        );
      }
    }
  }

  /// Presents nearest matching saved email suggestions to the user.
  Future<void> _presentEmailSuggestions(
    int sessionId,
    String enteredEmail,
    List<EmailSuggestion> suggestions,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = RecipientSelectionState.suggestingEmails;
    final count = suggestions.length > 5 ? 5 : suggestions.length;

    final buffer = StringBuffer();
    buffer.write('I found $count saved email suggestions from your contacts. ');

    for (int i = 0; i < count; i++) {
      final numberWord = _numberToWord(i + 1);
      final sugg = suggestions[i];
      final spokenEmail = EmailNormalizer.formatForSpeech(sugg.email);
      if (sugg.contactName != null && sugg.contactName!.isNotEmpty) {
        buffer.write('Say $numberWord for ${sugg.contactName}: $spokenEmail. ');
      } else {
        buffer.write('Say $numberWord for $spokenEmail. ');
      }
    }

    final spokenEntered = EmailNormalizer.formatForSpeech(enteredEmail);
    buffer.write('Or say use my entered address to keep $spokenEntered.');

    final prompt = buffer.toString().trim();
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForState(
      sessionId: sessionId,
      targetState: RecipientSelectionState.suggestingEmails,
      statusText: 'Listening for suggestion choice (say one, two, or use my entered address)...',
      onRecognized: (transcript) => _onEmailSuggestionChoiceRecognized(
        sessionId,
        transcript,
        suggestions,
        enteredEmail,
      ),
    );
  }

  /// Evaluates speech choice for email suggestions.
  Future<void> _onEmailSuggestionChoiceRecognized(
    int sessionId,
    String transcript,
    List<EmailSuggestion> suggestions,
    String enteredEmail,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    if (_isCancellationCommand(transcript)) {
      await cancelWorkflow();
      return;
    }

    final clean = transcript.trim().toLowerCase();

    // Check if user requests to keep their entered address
    if (clean.contains('entered') ||
        clean.contains('use my') ||
        clean.contains('my address') ||
        clean.contains('keep') ||
        clean.contains('manual') ||
        clean.contains('original')) {
      await proceedWithEnteredEmail();
      return;
    }

    // Try parsing numbered option (1..5)
    final selectedIndex = _parseOptionIndex(transcript);
    final count = suggestions.length > 5 ? 5 : suggestions.length;
    if (selectedIndex != null && selectedIndex >= 0 && selectedIndex < count) {
      await selectEmailSuggestion(suggestions[selectedIndex]);
      return;
    }

    // Try matching contact name or email username
    for (int i = 0; i < count; i++) {
      final s = suggestions[i];
      if (s.contactName != null &&
          clean.contains(s.contactName!.toLowerCase())) {
        await selectEmailSuggestion(s);
        return;
      }
      final sUser = s.email.split('@').first.toLowerCase();
      if (clean.contains(sUser)) {
        await selectEmailSuggestion(s);
        return;
      }
    }

    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback:
          'Option not recognized. Say one, two, or say use my entered address.',
      onRetry: () =>
          _presentEmailSuggestions(sessionId, enteredEmail, suggestions),
    );
  }

  /// Confirms and proceeds with the user's entered email address without using suggestions.
  Future<void> proceedWithEnteredEmail() async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;

    final email = _pendingManualEmail;
    if (email == null) {
      switchToManualEntry();
      return;
    }

    await _initiateConfirmation(
      sessionId: sessionId,
      recipient: ConfirmedRecipient(
        type: CommunicationType.email,
        displayName: null,
        destination: email,
        label: 'Manual entry',
        isManual: true,
      ),
    );
  }

  /// Selects a specific [EmailSuggestion] from the suggested list.
  Future<void> selectEmailSuggestion(EmailSuggestion suggestion) async {
    if (_isDisposed) return;
    final int sessionId = ++_activeSessionId;

    await _initiateConfirmation(
      sessionId: sessionId,
      recipient: ConfirmedRecipient(
        type: CommunicationType.email,
        displayName: suggestion.contactName,
        destination: suggestion.email,
        label: suggestion.label,
        isManual: false,
      ),
    );
  }

  /// Initiates explicit read-back and confirmation for the proposed [recipient].
  Future<void> _initiateConfirmation({
    required int sessionId,
    required ConfirmedRecipient recipient,
  }) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _stateNotifier.value = RecipientSelectionState.confirmingRecipient;
    _confirmedRecipientNotifier.value = recipient;

    final prompt = recipient.spokenConfirmationPrompt();
    _statusMessageNotifier.value = prompt;

    await _ttsService.speakAndWait(prompt);
    if (_isDisposed || sessionId != _activeSessionId) return;

    await _startListeningForState(
      sessionId: sessionId,
      targetState: RecipientSelectionState.listeningForConfirmation,
      statusText:
          'Listening for confirmation (say Yes, No, Retry, or Cancel)...',
      onRecognized: (transcript) =>
          _onConfirmationRecognized(sessionId, transcript, recipient),
    );
  }

  /// Explicit confirmation speech evaluator.
  Future<void> _onConfirmationRecognized(
    int sessionId,
    String transcript,
    ConfirmedRecipient recipient,
  ) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    final clean = transcript.trim().toLowerCase();

    // 1. Positive confirmation
    if (_isYesCommand(clean)) {
      await confirmRecipientExplicitly();
      return;
    }

    // 2. Negative rejection
    if (_isNoCommand(clean)) {
      _stateNotifier.value = RecipientSelectionState.idle;
      const feedback = 'Recipient rejected. Let us choose again.';
      _statusMessageNotifier.value = feedback;
      await _ttsService.speak(feedback);
      await askRecipientName();
      return;
    }

    // 3. Retry command
    if (clean.contains('retry') || clean.contains('again')) {
      await _initiateConfirmation(sessionId: sessionId, recipient: recipient);
      return;
    }

    // 4. Cancellation
    if (_isCancellationCommand(clean)) {
      await cancelWorkflow();
      return;
    }

    // Ambiguous confirmation response
    await _handleUnrecognizedChoice(
      sessionId: sessionId,
      feedback: 'Ambiguous response. Please say yes to confirm, no to change, or tap below.',
      onRetry: () =>
          _initiateConfirmation(sessionId: sessionId, recipient: recipient),
    );
  }

  /// Explicitly accepts and confirms the proposed recipient via speech or UI button tap.
  Future<void> confirmRecipientExplicitly() async {
    if (_isDisposed) return;
    ++_activeSessionId;

    await _sttService.stopListening();
    await _ttsService.stop();

    _stateNotifier.value = RecipientSelectionState.confirmed;
    final confirmedMsg = communicationType == CommunicationType.sms
        ? 'Recipient confirmed. Proceeding to message composition.'
        : 'Recipient confirmed. Email composition is not available yet.';
    _statusMessageNotifier.value = confirmedMsg;

    await _ttsService.speak(confirmedMsg);
  }

  /// Starts an active listening session guarded by [sessionId] and [targetState].
  Future<void> _startListeningForState({
    required int sessionId,
    required RecipientSelectionState targetState,
    required String statusText,
    required Function(String transcript) onRecognized,
  }) async {
    if (_isDisposed || sessionId != _activeSessionId) return;

    _hasProcessedFinalResult = false;
    _stateNotifier.value = targetState;
    _isListeningNotifier.value = true;
    _currentTranscript.value = '';

    // Select context-aware speech recognition settings
    final SpeechRecognitionContext speechContext;
    switch (targetState) {
      case RecipientSelectionState.listeningForName:
        speechContext = SpeechRecognitionContext.contactName;
        break;
      case RecipientSelectionState.manualEntry:
        speechContext = communicationType == CommunicationType.sms
            ? SpeechRecognitionContext.phoneNumber
            : SpeechRecognitionContext.emailAddress;
        break;
      case RecipientSelectionState.listeningForConfirmation:
      case RecipientSelectionState.suggestingEmails:
      case RecipientSelectionState.listeningForCandidateChoice:
      case RecipientSelectionState.listeningForDestinationChoice:
        speechContext = SpeechRecognitionContext.confirmation;
        break;
      default:
        speechContext = SpeechRecognitionContext.generalCommand;
        break;
    }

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
              _handleNoSpeechOrTimeout(
                sessionId,
                () => _retryActiveState(targetState),
              );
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
      context: speechContext,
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

  /// Re-triggers the speech prompt for the current state upon retry.
  void _retryActiveState(RecipientSelectionState state) {
    switch (state) {
      case RecipientSelectionState.listeningForName:
        askRecipientName();
        break;
      case RecipientSelectionState.listeningForCandidateChoice:
        if (_candidatesNotifier.value.isNotEmpty) {
          _presentMultipleCandidates(
            _activeSessionId,
            _candidatesNotifier.value,
          );
        }
        break;
      case RecipientSelectionState.listeningForDestinationChoice:
        if (_selectedCandidateNotifier.value != null) {
          final cand = _selectedCandidateNotifier.value!;
          _presentMultipleDestinations(
            _activeSessionId,
            cand,
            cand.destinationsFor(communicationType),
          );
        }
        break;
      case RecipientSelectionState.suggestingEmails:
        if (_pendingManualEmail != null &&
            _emailSuggestionsNotifier.value.isNotEmpty) {
          _presentEmailSuggestions(
            _activeSessionId,
            _pendingManualEmail!,
            _emailSuggestionsNotifier.value,
          );
        }
        break;
      case RecipientSelectionState.listeningForConfirmation:
        if (_confirmedRecipientNotifier.value != null) {
          _initiateConfirmation(
            sessionId: _activeSessionId,
            recipient: _confirmedRecipientNotifier.value!,
          );
        }
        break;
      default:
        break;
    }
  }

  /// Handles timeout or unrecognized speech with bounded retry limits.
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

  /// Handles unrecognized speech choices gracefully without crashing.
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

  /// Manually starts a microphone listening session for the current stage.
  Future<void> startManualListening() async {
    if (_isDisposed) return;
    _unsuccessfulSpeechAttempts = 0;

    switch (_stateNotifier.value) {
      case RecipientSelectionState.askingName:
      case RecipientSelectionState.listeningForName:
      case RecipientSelectionState.noMatchFound:
      case RecipientSelectionState.idle:
        await askRecipientName();
        break;
      case RecipientSelectionState.selectingCandidate:
      case RecipientSelectionState.listeningForCandidateChoice:
        if (_candidatesNotifier.value.isNotEmpty) {
          await _presentMultipleCandidates(
            ++_activeSessionId,
            _candidatesNotifier.value,
          );
        }
        break;
      case RecipientSelectionState.selectingDestination:
      case RecipientSelectionState.listeningForDestinationChoice:
        if (_selectedCandidateNotifier.value != null) {
          final cand = _selectedCandidateNotifier.value!;
          await _presentMultipleDestinations(
            ++_activeSessionId,
            cand,
            cand.destinationsFor(communicationType),
          );
        }
        break;
      case RecipientSelectionState.suggestingEmails:
        if (_pendingManualEmail != null &&
            _emailSuggestionsNotifier.value.isNotEmpty) {
          await _presentEmailSuggestions(
            ++_activeSessionId,
            _pendingManualEmail!,
            _emailSuggestionsNotifier.value,
          );
        }
        break;
      case RecipientSelectionState.confirmingRecipient:
      case RecipientSelectionState.listeningForConfirmation:
        if (_confirmedRecipientNotifier.value != null) {
          await _initiateConfirmation(
            sessionId: ++_activeSessionId,
            recipient: _confirmedRecipientNotifier.value!,
          );
        }
        break;
      case RecipientSelectionState.manualEntry:
        await _startListeningForState(
          sessionId: ++_activeSessionId,
          targetState: RecipientSelectionState.manualEntry,
          statusText: 'Listening for manual entry...',
          onRecognized: (transcript) {
            submitManualRecipient(transcript);
          },
        );
        break;
      default:
        break;
    }
  }

  /// Manually halts active microphone capture.
  Future<void> stopListening() async {
    if (_isDisposed) return;
    await _sttService.stopListening();
    _isListeningNotifier.value = false;
  }

  /// Safely cancels the entire workflow, terminating speech and discarding state.
  Future<void> cancelWorkflow() async {
    if (_isDisposed) return;
    _activeSessionId++;

    await _sttService.cancelListening();
    await _ttsService.stop();

    _isListeningNotifier.value = false;
    _stateNotifier.value = RecipientSelectionState.cancelled;
    _statusMessageNotifier.value = 'Interaction cancelled.';
    _currentTranscript.value = '';
    _confirmedRecipientNotifier.value = null;

    await _ttsService.speak('Interaction cancelled.');
  }

  /// Halts all activity when application moves to the background.
  void handleAppBackgrounded() {
    cancelWorkflow();
  }

  /// Disposes controller notifiers cleanly and safely.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _activeSessionId++;
    _sttService.cancelListening();
    _ttsService.stop();

    _stateNotifier.dispose();
    _currentTranscript.dispose();
    _isListeningNotifier.dispose();
    _statusMessageNotifier.dispose();
    _candidatesNotifier.dispose();
    _selectedCandidateNotifier.dispose();
    _confirmedRecipientNotifier.dispose();
    _errorMessageNotifier.dispose();
    _emailSuggestionsNotifier.dispose();
  }

  // --- Helper parsing methods ---

  static bool _isCancellationCommand(String input) {
    final clean = input.trim().toLowerCase();
    return clean == 'cancel' ||
        clean == 'stop' ||
        clean == 'never mind' ||
        clean == 'nevermind' ||
        clean == 'abort';
  }

  static bool _isYesCommand(String input) {
    final words = input.toLowerCase().split(RegExp(r'\s+'));
    return words.contains('yes') ||
        words.contains('yeah') ||
        words.contains('correct') ||
        words.contains('confirm') ||
        words.contains('proceed') ||
        words.contains('sure') ||
        words.contains('yep') ||
        words.contains('right');
  }

  static bool _isNoCommand(String input) {
    final words = input.toLowerCase().split(RegExp(r'\s+'));
    return words.contains('no') ||
        words.contains('nope') ||
        words.contains('wrong') ||
        words.contains('change') ||
        words.contains('incorrect');
  }

  static int? _parseOptionIndex(String input) {
    final clean = input.trim().toLowerCase();
    final words = clean.split(RegExp(r'\s+'));

    for (final word in words) {
      switch (word) {
        case '1':
        case 'one':
        case 'first':
          return 0;
        case '2':
        case 'two':
        case 'second':
          return 1;
        case '3':
        case 'three':
        case 'third':
          return 2;
        case '4':
        case 'four':
        case 'fourth':
          return 3;
        case '5':
        case 'five':
        case 'fifth':
          return 4;
      }
    }
    return null;
  }

  static String _numberToWord(int number) {
    switch (number) {
      case 1:
        return 'one';
      case 2:
        return 'two';
      case 3:
        return 'three';
      case 4:
        return 'four';
      case 5:
        return 'five';
      default:
        return number.toString();
    }
  }
}
