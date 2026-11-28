import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/communication/controllers/sms_composition_controller.dart';
import 'package:voicebridge/features/communication/services/sms_service.dart';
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
    return true;
  }

  @override
  Future<void> stopListening() async {
    isListeningState = false;
  }

  @override
  Future<void> cancelListening() async {
    isListeningState = false;
  }

  @override
  void dispose() {}

  void simulateSpeech(String words, bool isFinal) {
    if (activeResultCallback != null) {
      activeResultCallback!(words, isFinal);
    }
  }

  void simulateStatus(String status) {
    if (activeStatusCallback != null) {
      activeStatusCallback!(status);
    }
  }
}

class MockSmsLauncherImpl implements SmsLauncher {
  bool canLaunch = true;
  bool launchSuccess = true;
  Uri? launchedUri;

  @override
  Future<bool> canLaunchSms(Uri uri) async => canLaunch;

  @override
  Future<bool> launchSms(Uri uri) async {
    launchedUri = uri;
    return launchSuccess;
  }
}

void main() {
  const testRecipient = ConfirmedRecipient(
    type: CommunicationType.sms,
    displayName: 'Pappa',
    destination: '+919876543210',
    label: 'Mobile',
  );

  late MockTtsService mockTts;
  late MockSttService mockStt;
  late MockSmsLauncherImpl mockLauncher;
  late SmsService smsService;
  late SmsCompositionController controller;

  setUp(() {
    mockTts = MockTtsService();
    mockStt = MockSttService();
    mockLauncher = MockSmsLauncherImpl();
    smsService = SmsService(launcher: mockLauncher);

    controller = SmsCompositionController(
      initialRecipient: testRecipient,
      smsService: smsService,
      sttService: mockStt,
      ttsService: mockTts,
    );
  });

  tearDown(() {
    controller.dispose();
  });

  group('SmsCompositionController Workflow Tests', () {
    test(
      'startComposition speaks "What would you like to say?" and listens',
      () async {
        await controller.startComposition();

        expect(mockTts.spokenMessages, contains('What would you like to say?'));
        expect(
          controller.currentState,
          SmsCompositionState.listeningForMessage,
        );
        expect(controller.isListening, isTrue);
      },
    );

    test('Captures initial dictated message and enters review state', () async {
      await controller.startComposition();

      // Simulate recognition
      mockStt.simulateSpeech('Hello Pappa, arriving at 6 PM.', true);
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentDraft.message, 'Hello Pappa, arriving at 6 PM.');
      expect(controller.currentState, SmsCompositionState.reviewingDraft);
      expect(mockTts.spokenMessages, contains(contains('Message captured')));
    });

    test(
      'Continue dictating appends additional content without losing draft',
      () async {
        await controller.startComposition();
        mockStt.simulateSpeech('Hello Pappa.', true);
        await Future<void>.delayed(Duration.zero);

        expect(controller.currentDraft.message, 'Hello Pappa.');

        // Continue dictating
        await controller.continueDictating();
        expect(
          mockTts.spokenMessages,
          contains('Listening. Continue your message.'),
        );
        expect(
          controller.currentState,
          SmsCompositionState.listeningForMessage,
        );

        // Simulate additional speech
        mockStt.simulateSpeech('Please pick me up.', true);
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.currentDraft.message,
          'Hello Pappa. Please pick me up.',
        );
        expect(controller.currentState, SmsCompositionState.reviewingDraft);
      },
    );

    test(
      'Manual editing updates draft content and invalidates confirmation',
      () async {
        controller.updateMessageManually('Draft typed manually');
        expect(controller.currentDraft.message, 'Draft typed manually');
        expect(controller.currentDraft.isConfirmed, isFalse);
      },
    );

    test('Changing recipient preserves existing draft content', () async {
      controller.updateMessageManually('Keep this message intact');

      const newRecipient = ConfirmedRecipient(
        type: CommunicationType.sms,
        displayName: 'Rahul Sharma',
        destination: '+919999999999',
        label: 'Work',
      );

      controller.updateRecipient(newRecipient);

      expect(controller.currentDraft.recipient.displayName, 'Rahul Sharma');
      expect(controller.currentDraft.message, 'Keep this message intact');
    });

    test('readMessageAloud speaks draft content', () async {
      controller.updateMessageManually('Important update for you.');
      await controller.readMessageAloud();

      expect(
        mockTts.spokenMessages,
        contains(contains('Your message is: "Important update for you."')),
      );
    });

    test('Explicit final confirmation review speaks complete recipient and message', () async {
      controller.updateMessageManually('I will reach soon.');
      await controller.initiateFinalReview();

      expect(
        controller.currentState,
        SmsCompositionState.listeningForConfirmation,
      );
      final spoken = mockTts.spokenMessages.last;
      expect(spoken, contains('You are preparing an SMS to Pappa'));
      expect(spoken, contains('Your message is "I will reach soon."'));
      expect(
        spoken,
        contains('Say confirm to open your messaging application'),
      );
    });

    test('Saying confirm opens real Android SMS composer', () async {
      controller.updateMessageManually('Reaching in 10 minutes.');
      await controller.initiateFinalReview();

      // Simulate saying "confirm"
      mockStt.simulateSpeech('confirm', true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(mockLauncher.launchedUri, isNotNull);
      expect(mockLauncher.launchedUri!.path, '+919876543210');
      expect(
        mockLauncher.launchedUri!.queryParameters['body'],
        'Reaching in 10 minutes.',
      );
      expect(controller.currentState, SmsCompositionState.composerOpened);
      expect(
        mockTts.spokenMessages,
        contains(
          contains(
            'Messaging application opened. Review the message and use its Send button',
          ),
        ),
      );
    });

    test('Prevents duplicate composer launches on repeated requests', () async {
      controller.updateMessageManually('Single launch test');

      await controller.openSmsComposer();
      expect(mockLauncher.launchedUri, isNotNull);

      final firstUri = mockLauncher.launchedUri;
      // Second immediate call should be ignored
      await controller.openSmsComposer();
      expect(mockLauncher.launchedUri, equals(firstUri));
    });

    test(
      'Cancellation terminates speech and transitions to cancelled state',
      () async {
        await controller.startComposition();
        await controller.cancelWorkflow();

        expect(controller.currentState, SmsCompositionState.cancelled);
        expect(mockTts.spokenMessages, contains('SMS composition cancelled.'));
        expect(controller.isListening, isFalse);
      },
    );
  });
}
