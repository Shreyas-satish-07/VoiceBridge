import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/communication/models/sms_draft.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

void main() {
  group('SmsDraft Model Tests', () {
    const testRecipient = ConfirmedRecipient(
      type: CommunicationType.sms,
      displayName: 'Aarav Patel',
      destination: '+919876543210',
      label: 'Mobile',
    );

    const phoneOnlyRecipient = ConfirmedRecipient(
      type: CommunicationType.sms,
      displayName: null,
      destination: '+15551234567',
      label: 'Manual entry',
      isManual: true,
    );

    test('Initializes with correct default values', () {
      const draft = SmsDraft(recipient: testRecipient);
      expect(draft.message, isEmpty);
      expect(draft.hasContent, isFalse);
      expect(draft.characterCount, 0);
      expect(draft.isConfirmed, isFalse);
    });

    test('Calculates character count accurately', () {
      const draft = SmsDraft(
        recipient: testRecipient,
        message: 'Hello, this is VoiceBridge!',
      );
      expect(draft.hasContent, isTrue);
      expect(draft.characterCount, 27);
    });

    test('Appends additional dictation cleanly with single space', () {
      const draft = SmsDraft(
        recipient: testRecipient,
        message: 'Meeting at 3 PM.',
      );
      final updated = draft.append('Please bring the files.');
      expect(updated.message, 'Meeting at 3 PM. Please bring the files.');
      expect(updated.isConfirmed, isFalse);
    });

    test('Appending to empty message sets content without leading space', () {
      const draft = SmsDraft(recipient: testRecipient);
      final updated = draft.append('Hello world');
      expect(updated.message, 'Hello world');
    });

    test('Editing message content invalidates previous confirmation', () {
      const confirmedDraft = SmsDraft(
        recipient: testRecipient,
        message: 'Original message',
        isConfirmed: true,
      );
      expect(confirmedDraft.isConfirmed, isTrue);

      final edited = confirmedDraft.copyWith(message: 'Modified message');
      expect(edited.isConfirmed, isFalse);
    });

    test('Changing recipient invalidates previous confirmation', () {
      const confirmedDraft = SmsDraft(
        recipient: testRecipient,
        message: 'Hello',
        isConfirmed: true,
      );

      final changedRecipient = confirmedDraft.copyWith(
        recipient: phoneOnlyRecipient,
      );
      expect(changedRecipient.isConfirmed, isFalse);
    });

    test('Spoken review prompt formats named recipient correctly', () {
      const draft = SmsDraft(
        recipient: testRecipient,
        message: 'I am on my way.',
      );
      final prompt = draft.spokenReviewPrompt();

      expect(prompt, contains('You are preparing an SMS to Aarav Patel'));
      expect(prompt, contains('phone number plus 9 1 9 8 7 6 5 4 3 2 1 0'));
      expect(prompt, contains('Your message is "I am on my way."'));
      expect(
        prompt,
        contains(
          'Say confirm to open your messaging application, edit to make changes, or cancel.',
        ),
      );
    });

    test('Spoken review prompt formats phone-only recipient correctly', () {
      const draft = SmsDraft(
        recipient: phoneOnlyRecipient,
        message: 'Call me when free.',
      );
      final prompt = draft.spokenReviewPrompt();

      expect(prompt, contains('You are preparing an SMS to phone number'));
      expect(prompt, contains('plus 1 5 5 5 1 2 3 4 5 6 7'));
      expect(prompt, contains('Your message is "Call me when free."'));
    });
  });
}
