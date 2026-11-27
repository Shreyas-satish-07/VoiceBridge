import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/speech/models/voice_command.dart';
import 'package:voicebridge/features/speech/services/voice_command_service.dart';

void main() {
  const service = VoiceCommandService();

  group('VoiceCommandService Normalization Tests', () {
    test('Converts to lowercase and trims whitespace', () {
      expect(service.normalize('  SEND SMS  '), 'send sms');
    });

    test('Removes punctuation symbols', () {
      expect(service.normalize('Send SMS, please!'), 'send sms');
      expect(service.normalize('Help... me?'), 'help me');
    });

    test('Strips polite filler prefixes cleanly', () {
      expect(service.normalize('Please send an email'), 'send an email');
      expect(service.normalize('Can you please send a text'), 'send a text');
      expect(service.normalize('Can you help'), 'help');
    });
  });

  group('VoiceCommandService Command Parsing Tests', () {
    test('Parses SMS command variations correctly', () {
      final variations = [
        'send sms',
        'Send SMS',
        'send an sms',
        'send a text',
        'send a text message',
        'compose a message',
        'compose message',
        'sms',
        'Please send sms.',
      ];

      for (final input in variations) {
        final command = service.parse(input);
        expect(
          command.type,
          VoiceCommandType.sms,
          reason: 'Failed to recognize SMS variation: "$input"',
        );
        expect(
          command.spokenFeedback,
          contains('Opening SMS recipient selection'),
        );
      }
    });

    test('Parses Email command variations correctly', () {
      final variations = [
        'send email',
        'Send Email',
        'send an email',
        'compose an email',
        'compose email',
        'email',
        'Can you please send an email?',
      ];

      for (final input in variations) {
        final command = service.parse(input);
        expect(
          command.type,
          VoiceCommandType.email,
          reason: 'Failed to recognize Email variation: "$input"',
        );
        expect(
          command.spokenFeedback,
          contains('Opening Email recipient selection'),
        );
      }
    });

    test('Parses Help command variations correctly', () {
      final variations = [
        'help',
        'Help!',
        'instructions',
        'help me',
        'open help',
      ];

      for (final input in variations) {
        final command = service.parse(input);
        expect(
          command.type,
          VoiceCommandType.help,
          reason: 'Failed to recognize Help variation: "$input"',
        );
        expect(
          command.spokenFeedback,
          contains('Opening Help and Instructions dialog'),
        );
      }
    });

    test('Parses Repeat Instructions variations correctly', () {
      final variations = [
        'repeat instructions',
        'read instructions',
        'repeat help',
        'repeat',
      ];

      for (final input in variations) {
        final command = service.parse(input);
        expect(
          command.type,
          VoiceCommandType.repeatInstructions,
          reason: 'Failed to recognize Repeat variation: "$input"',
        );
      }
    });

    test('Parses Cancel command variations correctly', () {
      final variations = ['cancel', 'stop', 'never mind', 'nevermind'];

      for (final input in variations) {
        final command = service.parse(input);
        expect(
          command.type,
          VoiceCommandType.cancel,
          reason: 'Failed to recognize Cancel variation: "$input"',
        );
        expect(command.spokenFeedback, contains('Interaction cancelled'));
      }
    });

    test(
      'Handles unknown or unsupported phrases safely without false positives',
      () {
        final unknownPhrases = [
          'what is the weather today',
          'call mom',
          'play music',
          'open camera',
          'hello world',
        ];

        for (final input in unknownPhrases) {
          final command = service.parse(input);
          expect(
            command.type,
            VoiceCommandType.unknown,
            reason: 'Wrongly matched unknown phrase: "$input"',
          );
          expect(
            command.spokenFeedback,
            contains('Sorry, I did not recognize that command'),
          );
        }
      },
    );

    test('Handles empty and whitespace inputs gracefully', () {
      final command = service.parse('   ');
      expect(command.type, VoiceCommandType.unknown);
      expect(command.spokenFeedback, contains('No command detected'));
    });
  });
}
