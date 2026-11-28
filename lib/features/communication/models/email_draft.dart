import 'package:voicebridge/features/contacts/models/recipient.dart';

/// In-memory representation of an Email message draft.
///
/// Holds the selected confirmed recipient, subject line, body text,
/// field lengths, and explicit final confirmation state.
class EmailDraft {
  final ConfirmedRecipient recipient;
  final String subject;
  final String body;
  final bool isConfirmed;
  final DateTime? lastModified;

  const EmailDraft({
    required this.recipient,
    this.subject = '',
    this.body = '',
    this.isConfirmed = false,
    this.lastModified,
  });

  /// True if the subject line contains non-whitespace text.
  bool get hasSubject => subject.trim().isNotEmpty;

  /// True if the email body contains non-whitespace text.
  bool get hasBody => body.trim().isNotEmpty;

  /// True if either subject or body contains text.
  bool get hasContent => hasSubject || hasBody;

  /// Total character count of current subject.
  int get subjectLength => subject.length;

  /// Total character count of current body content.
  int get bodyLength => body.length;

  /// Returns a clean copy with updated fields.
  ///
  /// Any change to recipient, subject, or body content automatically invalidates
  /// previous final confirmation unless [isConfirmed] is explicitly specified.
  EmailDraft copyWith({
    ConfirmedRecipient? recipient,
    String? subject,
    String? body,
    bool? isConfirmed,
    DateTime? lastModified,
  }) {
    final bool contentChanged =
        (recipient != null && recipient != this.recipient) ||
        (subject != null && subject != this.subject) ||
        (body != null && body != this.body);

    return EmailDraft(
      recipient: recipient ?? this.recipient,
      subject: subject ?? this.subject,
      body: body ?? this.body,
      isConfirmed: isConfirmed ?? (contentChanged ? false : this.isConfirmed),
      lastModified: lastModified ?? DateTime.now(),
    );
  }

  /// Appends [addition] to the existing body with single space separation.
  EmailDraft appendBody(String addition) {
    final cleanAdd = addition.trim();
    if (cleanAdd.isEmpty) return this;

    final updated = hasBody ? '${body.trim()} $cleanAdd' : cleanAdd;
    return copyWith(body: updated, isConfirmed: false);
  }

  /// Spoken review prompt conforming to Milestone 7 requirements:
  /// "You are preparing an email to {name}, email address {spokenEmail}. Subject is {subject}. Body is {body}. Say confirm to open your email application, edit to make changes, or cancel."
  String spokenReviewPrompt() {
    final spokenEmail = formatEmailForSpeech(recipient.destination);
    final subj = hasSubject ? subject.trim() : 'No subject';
    final content = hasBody ? body.trim() : 'empty';

    if (recipient.displayName != null &&
        recipient.displayName!.trim().isNotEmpty) {
      return 'You are preparing an email to ${recipient.displayName!.trim()}, '
          'email address $spokenEmail. '
          'Subject is "$subj". '
          'Body is "$content". '
          'Say confirm to open your email application, edit to make changes, or cancel.';
    } else {
      return 'You are preparing an email to email address $spokenEmail. '
          'Subject is "$subj". '
          'Body is "$content". '
          'Say confirm to open your email application, edit to make changes, or cancel.';
    }
  }

  @override
  String toString() =>
      'EmailDraft(recipient: "${recipient.presentationName}", subject: "$subject", bodyLength: $bodyLength, confirmed: $isConfirmed)';
}
