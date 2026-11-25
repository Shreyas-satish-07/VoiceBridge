/// Supported voice command categories in VoiceBridge.
enum VoiceCommandType { sms, email, help, repeatInstructions, cancel, unknown }

/// Represents a parsed voice command with raw text, normalized text,
/// command category, and associated spoken response feedback.
class VoiceCommand {
  final VoiceCommandType type;
  final String rawText;
  final String normalizedText;
  final String spokenFeedback;

  const VoiceCommand({
    required this.type,
    required this.rawText,
    required this.normalizedText,
    required this.spokenFeedback,
  });

  @override
  String toString() =>
      'VoiceCommand(type: $type, normalized: "$normalizedText")';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VoiceCommand &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          normalizedText == other.normalizedText;

  @override
  int get hashCode => Object.hash(type, normalizedText);
}
