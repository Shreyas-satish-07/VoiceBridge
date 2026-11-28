import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/contacts/services/email_normalizer.dart';

void main() {
  group('EmailNormalizer Spoken Symbol Conversion Tests', () {
    test('Converts "at" and "at the rate of" to "@"', () {
      expect(
        EmailNormalizer.normalize('alex at example dot com'),
        'alex@example.com',
      );
      expect(
        EmailNormalizer.normalize('support at the rate of domain dot org'),
        'support@domain.org',
      );
      expect(
        EmailNormalizer.normalize('admin at sign site dot net'),
        'admin@site.net',
      );
    });

    test('Converts "dot", "underscore", "dash", "plus"', () {
      expect(
        EmailNormalizer.normalize('john dot doe at company dot com'),
        'john.doe@company.com',
      );
      expect(
        EmailNormalizer.normalize('jane underscore smith at mail dot com'),
        'jane_smith@mail.com',
      );
      expect(
        EmailNormalizer.normalize('service dash desk at tech dot io'),
        'service-desk@tech.io',
      );
      expect(
        EmailNormalizer.normalize('user plus tag at fastmail dot com'),
        'user+tag@fastmail.com',
      );
    });

    test('Converts spoken number words to digits', () {
      expect(
        EmailNormalizer.normalize('rakesh two zero zero five at gmail dot com'),
        'rakesh2005@gmail.com',
      );
      expect(
        EmailNormalizer.normalize('agent double zero seven at mi6 dot gov'),
        'agent007@mi6.gov',
      );
      expect(
        EmailNormalizer.normalize('user one two three four at test dot com'),
        'user1234@test.com',
      );
    });

    test('Removes internal whitespace and lowercases', () {
      expect(
        EmailNormalizer.normalize('   Alex . Smith @ Gmail . Com   '),
        'alex.smith@gmail.com',
      );
    });
  });

  group('EmailNormalizer RFC 5322 Syntax Validation Tests', () {
    test('Valid email addresses pass validation', () {
      final validSamples = [
        'user@example.com',
        'firstname.lastname@domain.co.in',
        'customer+support@sub.domain.org',
        'user_name@test.net',
        'rakesh2005@gmail.com',
      ];

      for (final email in validSamples) {
        final result = EmailNormalizer.validate(email);
        expect(result.isValid, isTrue, reason: 'Failed for $email');
        expect(result.normalizedEmail, email.toLowerCase());
        expect(result.errorMessage, isNull);
      }
    });

    test('Validates spoken input directly to normalized email', () {
      final result = EmailNormalizer.validate(
        'rakesh two zero zero five at gmail dot com',
      );
      expect(result.isValid, isTrue);
      expect(result.normalizedEmail, 'rakesh2005@gmail.com');
      expect(result.errorMessage, isNull);
    });

    test('Rejects input without "@" symbol', () {
      final result = EmailNormalizer.validate('no-at-sign.com');
      expect(result.isValid, isFalse);
      expect(result.errorMessage, contains('Missing "@" symbol'));
    });

    test('Rejects input with multiple "@" symbols', () {
      final result = EmailNormalizer.validate('user@sub@domain.com');
      expect(result.isValid, isFalse);
      expect(result.errorMessage, contains('Multiple "@" symbols'));
    });

    test('Rejects empty username (local part)', () {
      final result = EmailNormalizer.validate('@domain.com');
      expect(result.isValid, isFalse);
      expect(result.errorMessage, contains('missing the username'));
    });

    test('Rejects missing or invalid domain', () {
      final result1 = EmailNormalizer.validate('user@');
      expect(result1.isValid, isFalse);
      expect(result1.errorMessage, contains('missing the domain'));

      final result2 = EmailNormalizer.validate('user@nodot');
      expect(result2.isValid, isFalse);
      expect(result2.errorMessage, contains('domain must contain a period'));

      final result3 = EmailNormalizer.validate('user@.com');
      expect(result3.isValid, isFalse);
      expect(result3.errorMessage, contains('domain cannot start'));
    });
  });

  group('EmailNormalizer Spoken Read-Back Formatting Tests', () {
    test('Formats email for clear speech synthesis', () {
      final spoken = EmailNormalizer.formatForSpeech('rakesh2005@gmail.com');
      expect(spoken, 'rakesh 2 0 0 5 at gmail dot com');

      final spokenPlain = EmailNormalizer.formatForSpeech('alex@example.com');
      expect(spokenPlain, 'alex at example dot com');
    });
  });
}
