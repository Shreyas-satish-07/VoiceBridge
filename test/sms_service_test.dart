import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/communication/services/sms_service.dart';

class MockSmsLauncher implements SmsLauncher {
  bool canLaunchResult;
  bool launchResult;
  Uri? lastLaunchedUri;
  Uri? lastCanLaunchCheckedUri;

  MockSmsLauncher({this.canLaunchResult = true, this.launchResult = true});

  @override
  Future<bool> canLaunchSms(Uri uri) async {
    lastCanLaunchCheckedUri = uri;
    return canLaunchResult;
  }

  @override
  Future<bool> launchSms(Uri uri) async {
    lastLaunchedUri = uri;
    return launchResult;
  }
}

void main() {
  group('SmsService URI Construction and Encoding Tests', () {
    test('Constructs smsto URI with international country code preserved', () {
      final uri = SmsService.createSmsUri(
        phoneNumber: '+91 98765-43210',
        message: 'Hello Aarav',
        scheme: 'smsto',
      );

      expect(uri.scheme, 'smsto');
      expect(uri.path, '+919876543210');
      expect(uri.queryParameters['body'], 'Hello Aarav');
    });

    test(
      'Correctly encodes special characters, question marks, and ampersands',
      () {
        final uri = SmsService.createSmsUri(
          phoneNumber: '+15551234567',
          message: 'Coffee & tea? Yes! #meeting at 3:00 PM',
          scheme: 'smsto',
        );

        expect(
          uri.queryParameters['body'],
          'Coffee & tea? Yes! #meeting at 3:00 PM',
        );
        // Verify raw URI string contains encoded query string
        final rawUri = uri.toString();
        expect(rawUri, contains('Coffee'));
        expect(rawUri, contains('%26')); // encoded '&'
        expect(rawUri, contains('%3F')); // encoded '?'
      },
    );

    test('Preserves line breaks and multiline message content in URI', () {
      final uri = SmsService.createSmsUri(
        phoneNumber: '+919876543210',
        message: 'Line 1\nLine 2\nLine 3',
        scheme: 'smsto',
      );

      expect(uri.queryParameters['body'], 'Line 1\nLine 2\nLine 3');
      expect(uri.toString(), contains('%0A')); // encoded newline
    });

    test('Preserves Unicode characters and emojis in URI encoding', () {
      final uri = SmsService.createSmsUri(
        phoneNumber: '+919876543210',
        message: 'नमस्ते! See you soon 👍😊',
        scheme: 'smsto',
      );

      expect(uri.queryParameters['body'], 'नमस्ते! See you soon 👍😊');
    });
  });

  group('SmsService Android Composer Launch Tests', () {
    test(
      'Launches SMS composer successfully with valid recipient and message',
      () async {
        final mockLauncher = MockSmsLauncher(
          canLaunchResult: true,
          launchResult: true,
        );
        final service = SmsService(launcher: mockLauncher);

        final result = await service.openSmsComposer(
          phoneNumber: '+919876543210',
          message: 'Hello, this is a test SMS.',
        );

        expect(result.isSuccess, isTrue);
        expect(result.status, SmsLaunchStatus.success);
        expect(result.statusMessage, contains('Messaging application opened'));
        expect(mockLauncher.lastLaunchedUri, isNotNull);
        expect(mockLauncher.lastLaunchedUri!.path, '+919876543210');
        expect(
          mockLauncher.lastLaunchedUri!.queryParameters['body'],
          'Hello, this is a test SMS.',
        );
      },
    );

    test(
      'Falls back from smsto: to sms: scheme when smsto is unsupported',
      () async {
        final mockLauncher = MockSmsLauncher();
        // Only permit 'sms' scheme, reject 'smsto'
        mockLauncher.canLaunchResult = true;
        final service = SmsService(launcher: _FallbackSmsLauncher());

        final result = await service.openSmsComposer(
          phoneNumber: '+919876543210',
          message: 'Fallback test',
        );

        expect(result.isSuccess, isTrue);
        expect(result.uri!.scheme, 'sms');
      },
    );

    test('Rejects invalid phone number without attempting to launch', () async {
      final mockLauncher = MockSmsLauncher();
      final service = SmsService(launcher: mockLauncher);

      final result = await service.openSmsComposer(
        phoneNumber: '123', // < 7 digits, invalid E.164
        message: 'Hello',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, SmsLaunchStatus.invalidRecipient);
      expect(mockLauncher.lastLaunchedUri, isNull);
    });

    test(
      'Rejects empty or whitespace-only message without launching',
      () async {
        final mockLauncher = MockSmsLauncher();
        final service = SmsService(launcher: mockLauncher);

        final result = await service.openSmsComposer(
          phoneNumber: '+919876543210',
          message: '     ',
        );

        expect(result.isSuccess, isFalse);
        expect(result.status, SmsLaunchStatus.emptyMessage);
        expect(mockLauncher.lastLaunchedUri, isNull);
      },
    );

    test('Handles device with no available messaging app gracefully', () async {
      final mockLauncher = MockSmsLauncher(
        canLaunchResult: false,
        launchResult: false,
      );
      final service = SmsService(launcher: mockLauncher);

      final result = await service.openSmsComposer(
        phoneNumber: '+919876543210',
        message: 'Test message',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, SmsLaunchStatus.noAppAvailable);
      expect(
        result.statusMessage,
        contains('No compatible SMS messaging application found'),
      );
    });
  });
}

class _FallbackSmsLauncher implements SmsLauncher {
  Uri? lastLaunchedUri;

  @override
  Future<bool> canLaunchSms(Uri uri) async {
    // Only accepts 'sms' scheme, rejects 'smsto'
    return uri.scheme == 'sms';
  }

  @override
  Future<bool> launchSms(Uri uri) async {
    lastLaunchedUri = uri;
    return true;
  }
}
