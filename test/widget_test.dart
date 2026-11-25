import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/app.dart';
import 'package:voicebridge/features/home/screens/home_screen.dart';
import 'package:voicebridge/features/home/widgets/communication_action_card.dart';
import 'package:voicebridge/features/home/widgets/help_dialog.dart';
import 'package:voicebridge/features/home/widgets/home_header.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';

void main() {
  final List<String> spokenMessages = [];
  const sttChannel = MethodChannel('plugin.csdcorp.com/speech_to_text');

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
              call.method == 'setLanguage') {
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
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sttChannel, null);
  });

  group('VoiceBridge Milestone 4 Speech Recognition & UI Tests', () {
    testWidgets(
      'Triggers Milestone 4 audio welcome announcement and renders core UI',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // 1. Verify Milestone 4 Audio Welcome Announcement was spoken
        expect(spokenMessages.isNotEmpty, isTrue);
        expect(
          spokenMessages.first,
          contains(
            'Welcome to VoiceBridge, your accessible communication assistant',
          ),
        );
        expect(spokenMessages.first, contains('Voice commands are available'));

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

        // 6. Verify Communication Action Cards
        expect(find.byType(CommunicationActionCard), findsNWidgets(2));
        expect(find.text('Send SMS'), findsOneWidget);
        expect(find.text('Send Email'), findsOneWidget);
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
      'Tapping Replay Welcome Audio triggers Milestone 4 welcome message',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        final initialCount = spokenMessages.length;

        // Tap Replay Welcome Audio
        await tester.tap(find.text('Replay Welcome Audio'));
        await tester.pumpAndSettle();

        expect(spokenMessages.length, initialCount + 1);
        expect(
          spokenMessages.last,
          contains(
            'Welcome to VoiceBridge, your accessible communication assistant',
          ),
        );
      },
    );

    testWidgets(
      'Tapping SMS and Email cards triggers spoken feedback and dialogs',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // Tap SMS card
        await tester.ensureVisible(find.text('Send SMS'));
        await tester.tap(find.text('Send SMS'));
        await tester.pumpAndSettle();

        expect(
          spokenMessages.last,
          contains('Send SMS. Compose a text message'),
        );
        expect(find.text('SMS Feature Status'), findsOneWidget);
        await tester.tap(find.text('Understood'));
        await tester.pumpAndSettle();

        // Tap Email card
        await tester.ensureVisible(find.text('Send Email'));
        await tester.tap(find.text('Send Email'));
        await tester.pumpAndSettle();

        expect(spokenMessages.last, contains('Send Email. Compose an email'));
        expect(find.text('Email Feature Status'), findsOneWidget);
        await tester.tap(find.text('Understood'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'HelpDialog opens and displays Milestone 4 voice command instructions',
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
        expect(find.text('Supported Voice Commands'), findsOneWidget);
        expect(find.text('Current Status (Milestone 4)'), findsOneWidget);
        expect(
          find.textContaining('Speech recognition (Speech-to-Text) active'),
          findsOneWidget,
        );

        // Tap Close button
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        expect(find.byType(HelpDialog), findsNothing);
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

      addTearDown(() => tester.view.reset());
    });
  });
}
