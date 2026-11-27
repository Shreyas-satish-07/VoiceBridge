/// Supported communication channels for recipient selection.
enum CommunicationType { sms, email }

/// Explicit confirmation status for a recipient selection interaction.
enum RecipientConfirmationStatus { pending, confirmed, rejected }

/// A labeled destination value, such as a phone number or email address with its label
/// (e.g., "Mobile", "Home", "Work").
class LabeledValue {
  final String value;
  final String label;

  const LabeledValue({required this.value, required this.label});

  @override
  String toString() => '$label: $value';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LabeledValue &&
          runtimeType == other.runtimeType &&
          value == other.value &&
          label == other.label;

  @override
  int get hashCode => Object.hash(value, label);
}

/// Represents a contact candidate retrieved from device contacts matching a search query.
///
/// Contains only the information necessary for recipient identification and selection,
/// adhering strictly to privacy guidelines (no photos, accounts, or personal notes).
class ContactCandidate {
  final String id;
  final String displayName;
  final List<LabeledValue> phoneNumbers;
  final List<LabeledValue> emails;

  const ContactCandidate({
    required this.id,
    required this.displayName,
    this.phoneNumbers = const [],
    this.emails = const [],
  });

  /// Whether this contact has at least one phone number.
  bool get hasPhoneNumbers => phoneNumbers.isNotEmpty;

  /// Whether this contact has at least one email address.
  bool get hasEmails => emails.isNotEmpty;

  /// Returns available destinations for the requested [type].
  List<LabeledValue> destinationsFor(CommunicationType type) {
    switch (type) {
      case CommunicationType.sms:
        return phoneNumbers;
      case CommunicationType.email:
        return emails;
    }
  }

  /// Whether this contact can be used for the given [type].
  bool hasDestination(CommunicationType type) =>
      destinationsFor(type).isNotEmpty;

  @override
  String toString() =>
      'ContactCandidate(id: $id, name: "$displayName", phones: ${phoneNumbers.length}, emails: ${emails.length})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContactCandidate &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          displayName == other.displayName;

  @override
  int get hashCode => Object.hash(id, displayName);
}

/// Strongly typed recipient confirmed by the user for the current interaction.
///
/// Holds the validated destination (phone number or email) ready for the upcoming
/// composition and intent milestones.
class ConfirmedRecipient {
  final CommunicationType type;
  final String? displayName;
  final String destination;
  final String? label;
  final bool isManual;

  const ConfirmedRecipient({
    required this.type,
    this.displayName,
    required this.destination,
    this.label,
    this.isManual = false,
  });

  /// Name to present to user, falling back to destination if manual entry.
  String get presentationName => displayName ?? destination;

  /// Formatted read-back message for explicit Text-to-Speech confirmation.
  String spokenConfirmationPrompt() {
    final String targetName = displayName != null && displayName!.isNotEmpty
        ? displayName!
        : 'the manual recipient';

    if (type == CommunicationType.sms) {
      final spokenDigits = formatPhoneNumberForSpeech(destination);
      return 'You selected $targetName. The phone number is $spokenDigits. '
          'Is this correct? Say yes to confirm, or no to change.';
    } else {
      final spokenEmail = formatEmailForSpeech(destination);
      return 'You selected $targetName. The email address is $spokenEmail. '
          'Is this correct? Say yes to confirm, or no to change.';
    }
  }

  @override
  String toString() =>
      'ConfirmedRecipient(type: $type, name: "$displayName", destination: "$destination", manual: $isManual)';
}

/// Normalizes and cleans phone number strings.
///
/// Preserves leading `+` for international country codes, and strips all formatting
/// whitespace, hyphens, and brackets.
String normalizePhoneNumber(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';

  final bool hasLeadingPlus = trimmed.startsWith('+');
  final digitsOnly = trimmed.replaceAll(RegExp(r'\D'), '');

  if (hasLeadingPlus) {
    return '+$digitsOnly';
  }
  return digitsOnly;
}

/// Validates whether a phone number meets reasonable E.164 formatting conventions (7 to 15 digits).
bool isValidPhoneNumber(String raw) {
  final normalized = normalizePhoneNumber(raw);
  if (normalized.isEmpty) return false;

  final digits = normalized.startsWith('+')
      ? normalized.substring(1)
      : normalized;

  // E.164: 7 to 15 digits
  return digits.length >= 7 && digits.length <= 15;
}

/// Formats a phone number for clear, digit-by-digit spoken delivery via Text-to-Speech.
String formatPhoneNumberForSpeech(String phone) {
  final normalized = normalizePhoneNumber(phone);
  if (normalized.isEmpty) return '';

  final buffer = StringBuffer();
  for (int i = 0; i < normalized.length; i++) {
    final char = normalized[i];
    if (char == '+') {
      buffer.write('plus ');
    } else {
      buffer.write('$char ');
    }
  }
  return buffer.toString().trim();
}

/// Normalizes email addresses, handling spoken "at" and "dot" replacements.
String normalizeEmail(String raw) {
  String text = raw.trim().toLowerCase();
  if (text.isEmpty) return '';

  // Only convert spoken "at" if there is no literal '@' already
  if (!text.contains('@')) {
    text = text.replaceAll(
      RegExp(r'\s+(?:at the rate of|at the rate|at)\s+'),
      '@',
    );
    text = text.replaceAll(
      RegExp(r'^(?:at the rate of|at the rate|at)\s+'),
      '@',
    );
  }

  // Only convert spoken "dot" if surrounded by space or next to word boundary
  text = text.replaceAll(RegExp(r'\s+dot\s+|\s+dot\b|\bdot\s+'), '.');

  // Strip all internal whitespace
  text = text.replaceAll(RegExp(r'\s+'), '');

  return text;
}

/// Validates basic RFC 5322 email syntax.
bool isValidEmail(String raw) {
  final normalized = normalizeEmail(raw);
  if (normalized.isEmpty) return false;

  final emailRegex = RegExp(
    r'^[a-zA-Z0-9.!#$%&’*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$',
  );
  return emailRegex.hasMatch(normalized);
}

/// Formats an email address for natural, clear spoken Text-to-Speech articulation.
String formatEmailForSpeech(String email) {
  final normalized = normalizeEmail(email);
  if (normalized.isEmpty) return '';

  return normalized.replaceAll('@', ' at ').replaceAll('.', ' dot ');
}
