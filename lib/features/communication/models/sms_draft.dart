import 'package:voicebridge/features/contacts/models/recipient.dart';

/// In-memory representation of an SMS message draft.
///
/// Holds the selected confirmed recipient, current message content,
/// character count, and explicit final confirmation state.
class SmsDraft {
  final ConfirmedRecipient recipient;
  final String message;
  final bool isConfirmed;
  final DateTime? lastModified;

  const SmsDraft({
    required this.recipient,
    this.message = '',
    this.isConfirmed = false,
    this.lastModified,
  });

  /// True if the message contains non-whitespace text.
  bool get hasContent => message.trim().isNotEmpty;

  /// Total character count of current message content.
  int get characterCount => message.length;

  /// Returns a clean copy with updated fields.
  ///
  /// Any change to recipient or message content automatically invalidates
  /// previous final confirmation unless [isConfirmed] is explicitly specified.
  SmsDraft copyWith({
    ConfirmedRecipient? recipient,
    String? message,
    bool? isConfirmed,
    DateTime? lastModified,
  }) {
    final bool contentChanged =
        (message != null && message != this.message) ||
        (recipient != null && recipient != this.recipient);

    return SmsDraft(
      recipient: recipient ?? this.recipient,
      message: message ?? this.message,
      isConfirmed: isConfirmed ?? (contentChanged ? false : this.isConfirmed),
      lastModified: lastModified ?? DateTime.now(),
    );
  }

  /// Appends [addition] to the existing message with single space separation.
  SmsDraft append(String addition) {
    final cleanAdd = addition.trim();
    if (cleanAdd.isEmpty) return this;

    final updated = hasContent ? '${message.trim()} $cleanAdd' : cleanAdd;
    return copyWith(message: updated, isConfirmed: false);
  }

  /// Spoken review prompt conforming to Milestone 6 requirements:
  /// "You are preparing an SMS to {name}, phone number {digits}. Your message is {message}. Say confirm to open your messaging application, edit to make changes, or cancel."
  String spokenReviewPrompt() {
    final spokenNumber = formatPhoneNumberForSpeech(recipient.destination);
    final text = hasContent ? message.trim() : 'empty';

    if (recipient.displayName != null &&
        recipient.displayName!.trim().isNotEmpty) {
      return 'You are preparing an SMS to ${recipient.displayName!.trim()}, '
          'phone number $spokenNumber. '
          'Your message is "$text". '
          'Say confirm to open your messaging application, edit to make changes, or cancel.';
    } else {
      return 'You are preparing an SMS to phone number $spokenNumber. '
          'Your message is "$text". '
          'Say confirm to open your messaging application, edit to make changes, or cancel.';
    }
  }

  @override
  String toString() =>
      'SmsDraft(recipient: "${recipient.presentationName}", length: $characterCount, confirmed: $isConfirmed)';
}
