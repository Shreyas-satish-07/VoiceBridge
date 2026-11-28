import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/app.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/features/communication/controllers/email_composition_controller.dart';
import 'package:voicebridge/features/communication/controllers/sms_composition_controller.dart';
import 'package:voicebridge/features/communication/screens/email_composition_screen.dart';
import 'package:voicebridge/features/communication/screens/sms_composition_screen.dart';
import 'package:voicebridge/features/communication/services/email_service.dart';
import 'package:voicebridge/features/communication/services/sms_service.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/screens/recipient_selection_screen.dart';
import 'package:voicebridge/features/home/screens/home_screen.dart';
import 'package:voicebridge/features/home/widgets/communication_action_card.dart';
import 'package:voicebridge/features/home/widgets/help_dialog.dart';
import 'package:voicebridge/features/home/widgets/home_header.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';
import 'package:voicebridge/features/speech/services/stt_service.dart';

class _WidgetTestSmsLauncher implements SmsLauncher {
  Uri? launchedUri;

  @override
  Future<bool> canLaunchSms(Uri uri) async => true;

  @override
  Future<bool> launchSms(Uri uri) async {
    launchedUri = uri;
    return true;
  }
}

class _WidgetTestEmailLauncher implements EmailLauncher {
  Uri? launchedUri;

  @override
  Future<bool> canLaunchEmail(Uri uri) async => true;

  @override
  Future<bool> launchEmail(Uri uri) async {
    launchedUri = uri;
    return true;
  }
}

void main() {
  final List<String> spokenMessages = [];
  const sttChannel = MethodChannel('plugin.csdcorp.com/speech_to_text');
  const contactsChannel = MethodChannel('flutter_contacts');

  setUp(() {
    spokenMessages.clear();

    // Mock FlutterTts channel
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          MethodCall call,
        ) async {
          if (call.method == 'speak') {
            final text = call.arguments as String;
            spokenMessages.add(text);
            return 1;
          }
          if (call.method == 'stop') {
            return 1;
          }
          if (call.method == 'setSpeechRate' ||
              call.method == 'setVolume' ||
              call.method == 'setPitch' ||
              call.method == 'setLanguage' ||
              call.method == 'awaitSpeakCompletion') {
            return 1;
          }
          return 1;
        });

    // Mock SpeechToText platform channel
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sttChannel, (MethodCall call) async {
          if (call.method == 'has_permission') {
            return true;
          }
          if (call.method == 'initialize') {
            return true;
          }
          if (call.method == 'listen') {
            return true;
          }
          if (call.method == 'stop' || call.method == 'cancel') {
            return true;
          }
          if (call.method == 'locales') {
            return ['en_IN:English (India)', 'en_US:English (United States)'];
          }
          return true;
        });

    // Mock FlutterContacts platform channel
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(contactsChannel, (MethodCall call) async {
          if (call.method == 'permissions.check') {
            return 'granted';
          }
          if (call.method == 'permissions.request') {
            return 'granted';
          }
          if (call.method == 'crud.getAll') {
            return [];
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sttChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(contactsChannel, null);
  });

  group('VoiceBridge Milestone 7 UI & Navigation Tests', () {
    testWidgets(
      'Triggers Milestone 7 audio welcome announcement and renders core UI',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // 1. Verify Milestone 7 Audio Welcome Announcement was spoken
        expect(spokenMessages.isNotEmpty, isTrue);
        expect(
          spokenMessages.first,
          contains(
            'Welcome to VoiceBridge, your accessible communication assistant',
          ),
        );
        expect(
          spokenMessages.first,
          contains(
            'SMS and email recipient selection and message composition are active',
          ),
        );

        // 2. Verify HomeHeader is present
        expect(find.byType(HomeHeader), findsOneWidget);
        expect(find.text('VoiceBridge'), findsOneWidget);

        // 3. Verify Replay Welcome Audio button exists
        expect(find.text('Replay Welcome Audio'), findsOneWidget);

        // 4. Verify Welcome Section & Voice Button
        expect(find.text('How can we help?'), findsOneWidget);
        expect(find.byType(VoiceActionButton), findsOneWidget);
        expect(find.text('Start speaking'), findsOneWidget);

        // 5. Verify Speech Transcript Area is present
        expect(find.text('Status:'), findsOneWidget);

        // 6. Verify Communication Action Cards with active status
        expect(find.byType(CommunicationActionCard), findsNWidgets(2));
        expect(find.text('Send SMS'), findsOneWidget);
        expect(find.text('Send Email'), findsOneWidget);
        expect(find.text('SMS Composition Active'), findsOneWidget);
        expect(find.text('Email Composition Active'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping VoiceActionButton activates speech recognition and displays Listening state',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // Tap central microphone to start listening
        await tester.tap(find.byType(VoiceActionButton));
        await tester.pumpAndSettle();

        // Verify UI changes to active listening state
        expect(find.text('Listening...'), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);

        // Tap Cancel to abort session
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));

        // Returns to idle
        expect(find.text('Start speaking'), findsOneWidget);
        expect(find.text('Interaction cancelled.'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping SMS and Email cards navigates to RecipientSelectionScreen',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // 1. Tap SMS card
        await tester.ensureVisible(find.text('Send SMS'));
        await tester.tap(find.text('Send SMS'));
        await tester.pumpAndSettle();

        // Verify RecipientSelectionScreen opens for SMS
        expect(find.byType(RecipientSelectionScreen), findsOneWidget);
        expect(find.text('SMS Recipient'), findsOneWidget);

        // Pop back to home screen
        await tester.tap(find.byTooltip('Cancel and return to home'));
        await tester.pumpAndSettle();
        expect(find.byType(RecipientSelectionScreen), findsNothing);

        // 2. Tap Email card
        await tester.ensureVisible(find.text('Send Email'));
        await tester.tap(find.text('Send Email'));
        await tester.pumpAndSettle();

        // Verify RecipientSelectionScreen opens for Email
        expect(find.byType(RecipientSelectionScreen), findsOneWidget);
        expect(find.text('Email Recipient'), findsOneWidget);

        await tester.tap(find.byTooltip('Cancel and return to home'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'HelpDialog opens and displays Milestone 7 status and email instructions',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // Tap Help & Instructions
        await tester.ensureVisible(find.text('Help & Instructions'));
        await tester.tap(find.text('Help & Instructions'));
        await tester.pumpAndSettle();

        expect(
          spokenMessages.last,
          contains('Opening Help and Instructions dialog'),
        );

        // Verify HelpDialog contents
        expect(find.byType(HelpDialog), findsOneWidget);
        expect(find.text('How to Compose Email with Voice'), findsOneWidget);
        expect(find.text('Current Status (Milestone 7)'), findsOneWidget);
        expect(
          find.textContaining(
            'Voice-guided SMS & Email recipient selection and composition active',
          ),
          findsOneWidget,
        );

        // Tap Close button
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        expect(find.byType(HelpDialog), findsNothing);
      },
    );

    testWidgets(
      'RecipientSelectionScreen supports manual entry, validation, and explicit confirmation for SMS',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: RecipientSelectionScreen(
              communicationType: CommunicationType.sms,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to manual entry
        await tester.ensureVisible(find.text('Enter Recipient Manually'));
        await tester.tap(find.text('Enter Recipient Manually'));
        await tester.pumpAndSettle();

        expect(find.text('Enter Phone Number'), findsOneWidget);

        // Enter invalid short number
        await tester.enterText(find.byType(TextField), '123');
        await tester.tap(find.text('Confirm Manual Entry'));
        await tester.pumpAndSettle();

        expect(
          find.text('Please enter a valid phone number (7 to 15 digits).'),
          findsOneWidget,
        );

        // Enter valid number
        await tester.enterText(find.byType(TextField), '+919876543210');
        await tester.tap(find.text('Confirm Manual Entry'));
        await tester.pumpAndSettle();

        // Explicit confirmation card should now be displayed
        expect(
          find.widgetWithText(ElevatedButton, 'Confirm Recipient'),
          findsOneWidget,
        );
        expect(find.text('+919876543210'), findsOneWidget);

        // Tap Confirm Recipient
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Confirm Recipient'),
        );
        await tester.pumpAndSettle();

        // Success card shown
        expect(find.text('Recipient Confirmed!'), findsOneWidget);
        expect(
          find.textContaining(
            'Recipient confirmed. You can now compose and dictate your SMS message.',
          ),
          findsOneWidget,
        );
        expect(find.text('Compose SMS Message'), findsOneWidget);
      },
    );

    testWidgets(
      'RecipientSelectionScreen supports manual entry, validation, and explicit confirmation for Email',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: RecipientSelectionScreen(
              communicationType: CommunicationType.email,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to manual entry
        await tester.ensureVisible(find.text('Enter Recipient Manually'));
        await tester.tap(find.text('Enter Recipient Manually'));
        await tester.pumpAndSettle();

        expect(find.text('Enter Email Address'), findsOneWidget);

        // Enter invalid email
        await tester.enterText(find.byType(TextField), 'invalid-email');
        await tester.tap(find.text('Confirm Manual Entry'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Missing "@" symbol'), findsOneWidget);

        // Enter valid email
        await tester.enterText(find.byType(TextField), 'team@example.com');
        await tester.tap(find.text('Confirm Manual Entry'));
        await tester.pumpAndSettle();

        // Explicit confirmation card should now be displayed
        expect(
          find.widgetWithText(ElevatedButton, 'Confirm Recipient'),
          findsOneWidget,
        );
        expect(find.text('team@example.com'), findsOneWidget);

        // Tap Confirm Recipient
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Confirm Recipient'),
        );
        await tester.pumpAndSettle();

        // Success card shown
        expect(find.text('Recipient Confirmed!'), findsOneWidget);
        expect(
          find.textContaining(
            'Recipient confirmed. You can now compose and dictate your email.',
          ),
          findsOneWidget,
        );
        expect(find.text('Compose Email Message'), findsOneWidget);
      },
    );

    testWidgets(
      'SmsCompositionScreen renders recipient, character count, and opens SMS composer',
      (WidgetTester tester) async {
        const testRecipient = ConfirmedRecipient(
          type: CommunicationType.sms,
          displayName: 'Pappa',
          destination: '+919876543210',
          label: 'Mobile',
        );

        final mockLauncher = _WidgetTestSmsLauncher();
        final testController = SmsCompositionController(
          initialRecipient: testRecipient,
          initialMessage: 'Arriving soon at 5 PM',
          smsService: SmsService(launcher: mockLauncher),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: SmsCompositionScreen(
              recipient: testRecipient,
              controller: testController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify Confirmed Recipient Card
        expect(find.text('Pappa'), findsOneWidget);
        expect(find.text('+919876543210'), findsOneWidget);
        expect(find.text('Change'), findsOneWidget);

        // 2. Verify Message Input Field and Character Count
        expect(find.text('Arriving soon at 5 PM'), findsOneWidget);
        expect(find.text('21 characters'), findsOneWidget);

        // 3. Verify Action Buttons
        expect(find.text('Open SMS Composer'), findsOneWidget);
        expect(find.text('Continue Dictating'), findsOneWidget);
        expect(find.text('Read Message Aloud'), findsOneWidget);
        expect(find.text('Review & Verify'), findsOneWidget);

        // 4. Tap Open SMS Composer
        await tester.ensureVisible(find.text('Open SMS Composer'));
        await tester.tap(find.text('Open SMS Composer'));
        await tester.pumpAndSettle();

        // Verify Composer Opened Banner
        expect(find.text('Messaging Application Opened'), findsOneWidget);
        expect(
          find.text(
            'Review the message and use its Send button to complete sending.',
          ),
          findsOneWidget,
        );
        expect(find.text('Return to Home'), findsOneWidget);
      },
    );

    testWidgets(
      'EmailCompositionScreen renders recipient, subject, body, and opens Email composer',
      (WidgetTester tester) async {
        const testRecipient = ConfirmedRecipient(
          type: CommunicationType.email,
          displayName: 'Dr. Anita',
          destination: 'anita@clinic.org',
          label: 'Work',
        );

        final mockLauncher = _WidgetTestEmailLauncher();
        final testController = EmailCompositionController(
          initialRecipient: testRecipient,
          initialSubject: 'Appointment Follow-up',
          initialBody: 'Thank you for the consultation.',
          emailService: EmailService(launcher: mockLauncher),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: EmailCompositionScreen(
              recipient: testRecipient,
              controller: testController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify Confirmed Recipient Card
        expect(find.text('Dr. Anita'), findsOneWidget);
        expect(find.text('anita@clinic.org'), findsOneWidget);
        expect(find.text('Change'), findsOneWidget);

        // 2. Verify Subject and Body Input Fields
        expect(find.text('Appointment Follow-up'), findsOneWidget);
        expect(find.text('Thank you for the consultation.'), findsOneWidget);
        expect(find.text('31 characters'), findsOneWidget);

        // 3. Verify Action Buttons
        expect(find.text('Open Email App'), findsOneWidget);
        expect(find.text('Continue Dictating Body'), findsOneWidget);
        expect(find.text('Read Email Aloud'), findsOneWidget);
        expect(find.text('Review & Verify'), findsOneWidget);

        // 4. Tap Open Email App
        await tester.ensureVisible(find.text('Open Email App'));
        await tester.tap(find.text('Open Email App'));
        await tester.pumpAndSettle();

        // Verify Composer Opened Banner
        expect(find.text('Email Application Opened'), findsOneWidget);
        expect(
          find.text(
            'Review the email and use its Send button to complete sending.',
          ),
          findsOneWidget,
        );
        expect(find.text('Return to Home'), findsOneWidget);

        testController.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await SttService.instance.cancelListening();
        await TtsService.instance.stop();
      },
    );

    testWidgets(
      'EmailCompositionScreen renders without overflow at 200% font scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1280);
        tester.view.devicePixelRatio = 2.0;

        const testRecipient = ConfirmedRecipient(
          type: CommunicationType.email,
          displayName: 'Dr. Anita',
          destination: 'anita@clinic.org',
          label: 'Work',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(2.0),
                size: Size(400, 640),
              ),
              child: const EmailCompositionScreen(recipient: testRecipient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Compose Email'), findsOneWidget);
        expect(find.text('Dr. Anita'), findsOneWidget);
        expect(find.text('Open Email App'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await SttService.instance.cancelListening();
        await TtsService.instance.stop();
        addTearDown(() => tester.view.reset());
      },
    );

    testWidgets(
      'SmsCompositionScreen renders without overflow at 200% font scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1280);
        tester.view.devicePixelRatio = 2.0;

        const testRecipient = ConfirmedRecipient(
          type: CommunicationType.sms,
          displayName: 'Pappa',
          destination: '+919876543210',
          label: 'Mobile',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(2.0),
                size: Size(400, 640),
              ),
              child: const SmsCompositionScreen(
                recipient: testRecipient,
                initialMessage: 'Accessible text scaling test message',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Compose SMS'), findsOneWidget);
        expect(find.text('Pappa'), findsOneWidget);
        expect(find.text('Open SMS Composer'), findsOneWidget);

        addTearDown(() => tester.view.reset());
      },
    );

    testWidgets('Layout renders without overflow at 200% font scale', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1280);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2.0),
              size: Size(400, 640),
            ),
            child: const HomeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify elements remain visible without overflow
      expect(find.text('VoiceBridge'), findsOneWidget);
      expect(find.text('Replay Welcome Audio'), findsOneWidget);
      expect(find.text('Start speaking'), findsOneWidget);
      expect(find.text('Send SMS'), findsOneWidget);
      expect(find.text('Send Email'), findsOneWidget);

      addTearDown(() => tester.view.reset());
    });
  });
}
