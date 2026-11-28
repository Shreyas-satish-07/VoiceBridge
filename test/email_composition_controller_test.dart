import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/communication/controllers/email_composition_controller.dart';
import 'package:voicebridge/features/communication/services/email_service.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/speech/models/speech_recognition_config.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';

class MockTtsService implements TtsService {
  final List<String> spokenMessages = [];
  bool isSpeakingState = false;

  @override
  TtsState get currentState =>
      isSpeakingState ? TtsState.playing : TtsState.idle;

  @override
  ValueListenable<TtsState> get stateNotifier =>
      ValueNotifier<TtsState>(currentState);

  @override
  ValueListenable<String?> get lastSpokenText => ValueNotifier<String?>(
    spokenMessages.isEmpty ? null : spokenMessages.last,
  );

  @override
  bool get isSpeaking => isSpeakingState;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> speak(String text) async {
    spokenMessages.add(text);
    return true;
  }

  @override
  Future<void> speakAndWait(
    String text, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    spokenMessages.add(text);
  }

  @override
  Future<void> speakWelcomeMessage() async {
    spokenMessages.add('Welcome');
  }

  @override
  Future<bool> stop() async {
    isSpeakingState = false;
    return true;
  }

  @override
  void dispose() {}
}

class MockSttService implements SttService {
  bool isListeningState = false;
  Function(String words, bool isFinal)? activeResultCallback;
  Function(String status)? activeStatusCallback;
  Function(SpeechRecognitionError error)? activeErrorCallback;

  @override
  bool get isInitialized => true;

  @override
  bool get isAvailable => true;

  @override
  bool get isListening => isListeningState;

  @override
  Future<bool> get hasPermission => Future.value(true);

  @override
  String? get activeLocaleId => 'en_IN';

  @override
  Future<bool> initialize({
    Function(SpeechRecognitionError error)? onError,
    Function(String status)? onStatus,
  }) async {
    activeErrorCallback = onError;
    activeStatusCallback = onStatus;
    return true;
  }

  @override
  Future<bool> startListening({
    required Function(String words, bool isFinal) onResult,
    required Function(String status) onStatus,
    required Function(SpeechRecognitionError error) onError,
    SpeechRecognitionContext? context,
    Duration? listenFor,
    Duration? pauseFor,
  }) async {
    isListeningState = true;
    activeResultCallback = onResult;
    activeStatusCallback = onStatus;
    activeErrorCallback = onError;
    return true;
  }

  @override
  Future<void> stopListening() async {
    isListeningState = false;
    activeStatusCallback?.call('done');
  }

  @override
  Future<void> cancelListening() async {
    isListeningState = false;
    activeStatusCallback?.call('notListening');
  }

  void simulateSpeechResult(String words, bool isFinal) {
    activeResultCallback?.call(words, isFinal);
  }

  @override
  void dispose() {}
}

class MockEmailLauncher implements EmailLauncher {
  bool canLaunchResult;
  bool launchResult;
  Uri? lastLaunchedUri;

  MockEmailLauncher({this.canLaunchResult = true, this.launchResult = true});

  @override
  Future<bool> canLaunchEmail(Uri uri) async => canLaunchResult;

  @override
  Future<bool> launchEmail(Uri uri) async {
    lastLaunchedUri = uri;
    return launchResult;
  }
}

void main() {
  group('EmailCompositionController Tests', () {
    const testRecipient = ConfirmedRecipient(
      type: CommunicationType.email,
      displayName: 'Rahul Verma',
      destination: 'rahul.verma@example.com',
      label: 'Work',
    );

    late MockTtsService mockTts;
    late MockSttService mockStt;
    late MockEmailLauncher mockLauncher;
    late EmailService emailService;
    late EmailCompositionController controller;

    setUp(() {
      mockTts = MockTtsService();
      mockStt = MockSttService();
      mockLauncher = MockEmailLauncher();
      emailService = EmailService(launcher: mockLauncher);
      controller = EmailCompositionController(
        initialRecipient: testRecipient,
        emailService: emailService,
        sttService: mockStt,
        ttsService: mockTts,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test('Initializes in idle state with provided recipient', () {
      expect(controller.currentState, EmailCompositionState.idle);
      expect(controller.currentDraft.recipient.displayName, 'Rahul Verma');
      expect(
        controller.currentDraft.recipient.destination,
        'rahul.verma@example.com',
      );
      expect(controller.hasNonEmptyDraft, isFalse);
    });

    test('startComposition prompts for subject and listens', () async {
      await controller.startComposition();

      expect(
        controller.currentState,
        EmailCompositionState.listeningForSubject,
      );
      expect(controller.isListening, isTrue);
      expect(
        mockTts.spokenMessages,
        contains('What is the subject of your email?'),
      );
    });

    test(
      'Sequential flow: subject dictation leads to body dictation, then review',
      () async {
        await controller.startComposition();

        // 1. Dictate subject
        mockStt.simulateSpeechResult('Team Meeting Agenda', true);
        await Future<void>.delayed(Duration.zero);

        expect(controller.currentDraft.subject, 'Team Meeting Agenda');
        expect(controller.currentState, EmailCompositionState.listeningForBody);
        expect(
          mockTts.spokenMessages,
          contains('What would you like to say in your email?'),
        );

        // 2. Dictate body
        mockStt.simulateSpeechResult(
          'Let us review quarterly milestones.',
          true,
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.currentDraft.body,
          'Let us review quarterly milestones.',
        );
        expect(controller.currentState, EmailCompositionState.reviewingDraft);
        expect(mockTts.spokenMessages.last, contains('Email draft ready'));
      },
    );

    test('Skipping subject proceeds cleanly to body dictation', () async {
      await controller.startComposition();

      mockStt.simulateSpeechResult('skip', true);
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentDraft.subject, isEmpty);
      expect(controller.currentState, EmailCompositionState.listeningForBody);
    });

    test(
      'dictateSubject solely re-dictates subject and returns to review',
      () async {
        controller.updateBodyManually('Existing body');

        await controller.dictateSubject();
        expect(
          controller.currentState,
          EmailCompositionState.listeningForSubject,
        );

        mockStt.simulateSpeechResult('Updated Subject', true);
        await Future<void>.delayed(Duration.zero);

        expect(controller.currentDraft.subject, 'Updated Subject');
        expect(controller.currentDraft.body, 'Existing body');
        expect(controller.currentState, EmailCompositionState.reviewingDraft);
      },
    );

    test(
      'continueDictatingBody appends newly spoken content to body',
      () async {
        controller.updateBodyManually('First line.');

        await controller.continueDictatingBody();
        expect(controller.currentState, EmailCompositionState.listeningForBody);

        mockStt.simulateSpeechResult('Second line.', true);
        await Future<void>.delayed(Duration.zero);

        expect(controller.currentDraft.body, 'First line. Second line.');
        expect(controller.currentState, EmailCompositionState.reviewingDraft);
      },
    );

    test('Manual updates change draft and invalidate prior confirmation', () {
      controller.updateSubjectManually('Manual Subject');
      controller.updateBodyManually('Manual Body');

      expect(controller.currentDraft.subject, 'Manual Subject');
      expect(controller.currentDraft.body, 'Manual Body');
      expect(controller.currentDraft.isConfirmed, isFalse);
      expect(controller.hasNonEmptyDraft, isTrue);
    });

    test('readEmailAloud speaks recipient, subject, and body', () async {
      controller.updateSubjectManually('Quarterly Review');
      controller.updateBodyManually('Great progress this quarter.');

      await controller.readEmailAloud();

      expect(
        mockTts.spokenMessages.last,
        contains(
          'Email to Rahul Verma. Subject: Quarterly Review. Body: Great progress this quarter.',
        ),
      );
    });

    test(
      'initiateFinalReview speaks prompt and listens for confirmation',
      () async {
        controller.updateSubjectManually('Launch Date');
        controller.updateBodyManually('The launch is set for next Monday.');

        await controller.initiateFinalReview();

        expect(
          controller.currentState,
          EmailCompositionState.listeningForConfirmation,
        );
        expect(
          mockTts.spokenMessages.any(
            (msg) => msg.contains('You are preparing an email to Rahul Verma'),
          ),
          isTrue,
        );
      },
    );

    test(
      'Confirm command launches email composer with pre-populated fields',
      () async {
        controller.updateSubjectManually('Hello');
        controller.updateBodyManually('World');

        await controller.initiateFinalReview();
        mockStt.simulateSpeechResult('confirm', true);
        await Future<void>.delayed(Duration.zero);

        expect(controller.currentState, EmailCompositionState.composerOpened);
        expect(mockLauncher.lastLaunchedUri, isNotNull);
        expect(mockLauncher.lastLaunchedUri!.scheme, 'mailto');
        expect(mockLauncher.lastLaunchedUri!.path, 'rahul.verma@example.com');
        expect(
          mockLauncher.lastLaunchedUri!.queryParameters['subject'],
          'Hello',
        );
        expect(mockLauncher.lastLaunchedUri!.queryParameters['body'], 'World');
      },
    );

    test('Cancellation command safely cancels workflow', () async {
      await controller.startComposition();
      await controller.cancelWorkflow();

      expect(controller.currentState, EmailCompositionState.cancelled);
      expect(mockTts.spokenMessages.last, 'Email composition cancelled.');
    });

    test('clearDraft resets subject and body content', () {
      controller.updateSubjectManually('Some Subject');
      controller.updateBodyManually('Some Body');
      expect(controller.hasNonEmptyDraft, isTrue);

      controller.clearDraft();
      expect(controller.currentDraft.subject, isEmpty);
      expect(controller.currentDraft.body, isEmpty);
      expect(controller.hasNonEmptyDraft, isFalse);
    });
  });
}
