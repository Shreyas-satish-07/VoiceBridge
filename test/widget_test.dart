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

  setUp(() {
    spokenMessages.clear();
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
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  group('VoiceBridge Milestone 3 Text-to-Speech & UI Tests', () {
    testWidgets(
      'Triggers audio welcome announcement on launch and renders core UI',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // 1. Verify Audio Welcome Announcement was spoken
        expect(spokenMessages.isNotEmpty, isTrue);
        expect(
          spokenMessages.first,
          contains(
            'Welcome to VoiceBridge. Voice-based accessible communication system',
          ),
        );

        // 2. Verify HomeHeader is present
        expect(find.byType(HomeHeader), findsOneWidget);
        expect(find.text('VoiceBridge'), findsOneWidget);
        expect(find.text('Accessible communication'), findsOneWidget);

        // 3. Verify Replay Welcome Audio button exists
        expect(find.text('Replay Welcome Audio'), findsOneWidget);
        expect(find.byIcon(Icons.volume_up), findsOneWidget);

        // 4. Verify Welcome Section & Voice Button
        expect(find.text('How can we help?'), findsOneWidget);
        expect(find.byType(VoiceActionButton), findsOneWidget);

        // 5. Verify Communication Action Cards
        expect(find.byType(CommunicationActionCard), findsNWidgets(2));
        expect(find.text('Send SMS'), findsOneWidget);
        expect(find.text('Send Email'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping Replay Welcome Audio triggers audio welcome message again',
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
            'Welcome to VoiceBridge. Voice-based accessible communication system',
          ),
        );
      },
    );

    testWidgets(
      'Tapping VoiceActionButton triggers spoken audio feedback and status dialog',
      (WidgetTester tester) async {
        await tester.pumpWidget(const VoiceBridgeApp());
        await tester.pumpAndSettle();

        // Tap central microphone
        await tester.tap(find.byType(VoiceActionButton));
        await tester.pumpAndSettle();

        // Verify spoken feedback was given
        expect(
          spokenMessages.last,
          contains('Voice interaction is unavailable in this milestone'),
        );

        // Verify status dialog is presented
        expect(find.text('Voice Interaction Status'), findsOneWidget);

        // Dismiss dialog
        await tester.tap(find.text('Understood'));
        await tester.pumpAndSettle();
        expect(find.text('Voice Interaction Status'), findsNothing);
      },
    );

    testWidgets('Tapping SMS and Email cards triggers spoken audio feedback', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const VoiceBridgeApp());
      await tester.pumpAndSettle();

      // Ensure SMS card is visible and tap
      await tester.ensureVisible(find.text('Send SMS'));
      await tester.tap(find.text('Send SMS'));
      await tester.pumpAndSettle();

      expect(spokenMessages.last, contains('Send SMS. Compose a text message'));
      expect(find.text('SMS Feature Status'), findsOneWidget);
      await tester.tap(find.text('Understood'));
      await tester.pumpAndSettle();

      // Ensure Email card is visible in scrollable and tap
      await tester.ensureVisible(find.text('Send Email'));
      await tester.tap(find.text('Send Email'));
      await tester.pumpAndSettle();

      expect(spokenMessages.last, contains('Send Email. Compose an email'));
      expect(find.text('Email Feature Status'), findsOneWidget);
      await tester.tap(find.text('Understood'));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'HelpDialog opens with spoken feedback and reflects Milestone 3 status',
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
        expect(find.text('Current Status (Milestone 3)'), findsOneWidget);
        expect(
          find.textContaining('Text-to-Speech (TTS) integration active'),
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
