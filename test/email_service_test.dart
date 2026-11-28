import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/communication/services/email_service.dart';

class MockEmailLauncher implements EmailLauncher {
  bool canLaunchResult;
  bool launchResult;
  Uri? lastLaunchedUri;
  Uri? lastCanLaunchCheckedUri;

  MockEmailLauncher({this.canLaunchResult = true, this.launchResult = true});

  @override
  Future<bool> canLaunchEmail(Uri uri) async {
    lastCanLaunchCheckedUri = uri;
    return canLaunchResult;
  }

  @override
  Future<bool> launchEmail(Uri uri) async {
    lastLaunchedUri = uri;
    return launchResult;
  }
}

void main() {
  group('EmailService URI Construction and Encoding Tests', () {
    test('Constructs mailto URI with valid email, subject, and body', () {
      final uri = EmailService.createEmailUri(
        email: 'priya@example.com',
        subject: 'Meeting Tomorrow',
        body: 'Hi Priya, see you tomorrow.',
      );

      expect(uri.scheme, 'mailto');
      expect(uri.path, 'priya@example.com');
      expect(uri.queryParameters['subject'], 'Meeting Tomorrow');
      expect(uri.queryParameters['body'], 'Hi Priya, see you tomorrow.');
    });

    test(
      'Correctly encodes special characters, question marks, and ampersands',
      () {
        final uri = EmailService.createEmailUri(
          email: 'research@uni.edu',
          subject: 'Q&A Session? Yes & No!',
          body: 'Discussion on R&D #agenda with 100% attendance?',
        );

        expect(uri.queryParameters['subject'], 'Q&A Session? Yes & No!');
        expect(
          uri.queryParameters['body'],
          'Discussion on R&D #agenda with 100% attendance?',
        );

        final rawUri = uri.toString();
        expect(rawUri, contains('%26')); // encoded '&'
        expect(rawUri, contains('%3F')); // encoded '?'
      },
    );

    test('Preserves line breaks and multiline body in mailto URI', () {
      final uri = EmailService.createEmailUri(
        email: 'team@company.com',
        subject: 'Weekly Notes',
        body: 'Line 1: Updates\nLine 2: Action items\nLine 3: Next steps',
      );

      expect(
        uri.queryParameters['body'],
        'Line 1: Updates\nLine 2: Action items\nLine 3: Next steps',
      );
      expect(uri.toString(), contains('%0A'));
    });

    test('Preserves Unicode characters and emojis in URI encoding', () {
      final uri = EmailService.createEmailUri(
        email: 'contact@domain.in',
        subject: 'शुभकामनाएं 🎉',
        body: 'नमस्ते! All the best 👍',
      );

      expect(uri.queryParameters['subject'], 'शुभकामनाएं 🎉');
      expect(uri.queryParameters['body'], 'नमस्ते! All the best 👍');
    });

    test('Handles null or empty subject gracefully', () {
      final uri = EmailService.createEmailUri(
        email: 'user@example.com',
        subject: '',
        body: 'Just a body without subject',
      );

      expect(uri.queryParameters['subject'], isNull);
      expect(uri.queryParameters['body'], 'Just a body without subject');
    });
  });

  group('EmailService Android Composer Launch Tests', () {
    test(
      'Launches email composer successfully with valid parameters',
      () async {
        final mockLauncher = MockEmailLauncher(
          canLaunchResult: true,
          launchResult: true,
        );
        final service = EmailService(launcher: mockLauncher);

        final result = await service.openEmailComposer(
          email: 'director@organization.org',
          subject: 'Annual Report',
          body: 'Please find attached the draft report.',
        );

        expect(result.isSuccess, isTrue);
        expect(result.status, EmailLaunchStatus.success);
        expect(result.statusMessage, contains('Email application opened'));
        expect(mockLauncher.lastLaunchedUri, isNotNull);
        expect(mockLauncher.lastLaunchedUri!.scheme, 'mailto');
        expect(mockLauncher.lastLaunchedUri!.path, 'director@organization.org');
      },
    );

    test(
      'Rejects invalid email address without attempting to launch',
      () async {
        final mockLauncher = MockEmailLauncher();
        final service = EmailService(launcher: mockLauncher);

        final result = await service.openEmailComposer(
          email: 'not-a-valid-email',
          subject: 'Subject',
          body: 'Body text',
        );

        expect(result.isSuccess, isFalse);
        expect(result.status, EmailLaunchStatus.invalidRecipient);
        expect(mockLauncher.lastLaunchedUri, isNull);
      },
    );

    test('Rejects empty or whitespace-only body without launching', () async {
      final mockLauncher = MockEmailLauncher();
      final service = EmailService(launcher: mockLauncher);

      final result = await service.openEmailComposer(
        email: 'valid@example.com',
        subject: 'Subject',
        body: '   ',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, EmailLaunchStatus.emptyBody);
      expect(mockLauncher.lastLaunchedUri, isNull);
    });

    test('Handles device with no available email app gracefully', () async {
      final mockLauncher = MockEmailLauncher(canLaunchResult: false);
      final service = EmailService(launcher: mockLauncher);

      final result = await service.openEmailComposer(
        email: 'test@example.com',
        subject: 'Subject',
        body: 'Body text',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, EmailLaunchStatus.noAppAvailable);
      expect(
        result.statusMessage,
        contains('No email application is available'),
      );
      expect(mockLauncher.lastLaunchedUri, isNull);
    });
  });
}
