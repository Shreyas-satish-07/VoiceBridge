import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/communication/models/email_draft.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

void main() {
  group('EmailDraft Model Tests', () {
    const testRecipient = ConfirmedRecipient(
      type: CommunicationType.email,
      displayName: 'Priya Sharma',
      destination: 'priya.sharma@example.com',
      label: 'Work',
    );

    const emailOnlyRecipient = ConfirmedRecipient(
      type: CommunicationType.email,
      displayName: null,
      destination: 'support@service.org',
      label: 'Manual entry',
      isManual: true,
    );

    test('Initializes with correct default values', () {
      const draft = EmailDraft(recipient: testRecipient);
      expect(draft.subject, isEmpty);
      expect(draft.body, isEmpty);
      expect(draft.hasSubject, isFalse);
      expect(draft.hasBody, isFalse);
      expect(draft.hasContent, isFalse);
      expect(draft.subjectLength, 0);
      expect(draft.bodyLength, 0);
      expect(draft.isConfirmed, isFalse);
    });

    test('Calculates character counts accurately', () {
      const draft = EmailDraft(
        recipient: testRecipient,
        subject: 'Project Update',
        body: 'Here is the summary of progress.',
      );
      expect(draft.hasSubject, isTrue);
      expect(draft.hasBody, isTrue);
      expect(draft.hasContent, isTrue);
      expect(draft.subjectLength, 14);
      expect(draft.bodyLength, 32);
    });

    test('Appends additional dictation to body cleanly with single space', () {
      const draft = EmailDraft(
        recipient: testRecipient,
        subject: 'Status',
        body: 'Initial paragraph.',
      );
      final updated = draft.appendBody('Second paragraph.');
      expect(updated.body, 'Initial paragraph. Second paragraph.');
      expect(updated.isConfirmed, isFalse);
    });

    test('Appending to empty body sets content without leading space', () {
      const draft = EmailDraft(recipient: testRecipient);
      final updated = draft.appendBody('Brand new message body');
      expect(updated.body, 'Brand new message body');
    });

    test('Editing subject content invalidates previous confirmation', () {
      const confirmedDraft = EmailDraft(
        recipient: testRecipient,
        subject: 'Original Subject',
        body: 'Body content',
        isConfirmed: true,
      );
      expect(confirmedDraft.isConfirmed, isTrue);

      final edited = confirmedDraft.copyWith(subject: 'New Subject');
      expect(edited.isConfirmed, isFalse);
    });

    test('Editing body content invalidates previous confirmation', () {
      const confirmedDraft = EmailDraft(
        recipient: testRecipient,
        subject: 'Subject',
        body: 'Original Body',
        isConfirmed: true,
      );
      expect(confirmedDraft.isConfirmed, isTrue);

      final edited = confirmedDraft.copyWith(body: 'Modified Body');
      expect(edited.isConfirmed, isFalse);
    });

    test('Changing recipient invalidates previous confirmation', () {
      const confirmedDraft = EmailDraft(
        recipient: testRecipient,
        subject: 'Subject',
        body: 'Body',
        isConfirmed: true,
      );

      final changedRecipient = confirmedDraft.copyWith(
        recipient: emailOnlyRecipient,
      );
      expect(changedRecipient.isConfirmed, isFalse);
    });

    test('Spoken review prompt formats named recipient correctly', () {
      const draft = EmailDraft(
        recipient: testRecipient,
        subject: 'Weekly Review',
        body: 'Everything is on schedule.',
      );
      final prompt = draft.spokenReviewPrompt();

      expect(prompt, contains('You are preparing an email to Priya Sharma'));
      expect(
        prompt,
        contains('email address priya dot sharma at example dot com'),
      );
      expect(prompt, contains('Subject is "Weekly Review"'));
      expect(prompt, contains('Body is "Everything is on schedule."'));
      expect(
        prompt,
        contains(
          'Say confirm to open your email application, edit to make changes, or cancel.',
        ),
      );
    });

    test('Spoken review prompt formats email-only recipient correctly', () {
      const draft = EmailDraft(
        recipient: emailOnlyRecipient,
        subject: 'Inquiry',
        body: 'Need more information.',
      );
      final prompt = draft.spokenReviewPrompt();

      expect(
        prompt,
        contains(
          'You are preparing an email to email address support at service dot org',
        ),
      );
      expect(prompt, contains('Subject is "Inquiry"'));
      expect(prompt, contains('Body is "Need more information."'));
    });

    test('Spoken review prompt handles empty subject and body gracefully', () {
      const draft = EmailDraft(recipient: testRecipient);
      final prompt = draft.spokenReviewPrompt();

      expect(prompt, contains('Subject is "No subject"'));
      expect(prompt, contains('Body is "empty"'));
    });
  });
}
