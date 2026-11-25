import 'package:voicebridge/features/speech/models/voice_command.dart';

/// Rule-based, deliberate voice command interpreter.
///
/// Normalizes speech transcripts and maps them strictly to supported VoiceBridge
/// command categories without relying on unpredictable external AI or loose substring matches.
class VoiceCommandService {
  const VoiceCommandService();

  static const Set<String> _smsCommands = {
    'send sms',
    'send an sms',
    'send a text',
    'send a text message',
    'compose a message',
    'compose message',
    'sms',
  };

  static const Set<String> _emailCommands = {
    'send email',
    'send an email',
    'compose an email',
    'compose email',
    'email',
  };

  static const Set<String> _helpCommands = {
    'help',
    'instructions',
    'help me',
    'open help',
  };

  static const Set<String> _repeatCommands = {
    'repeat instructions',
    'read instructions',
    'repeat help',
    'repeat',
  };

  static const Set<String> _cancelCommands = {
    'cancel',
    'stop',
    'never mind',
    'nevermind',
  };

  /// Normalizes spoken text by:
  /// 1. Converting to lowercase.
  /// 2. Removing punctuation and symbols.
  /// 3. Collapsing multiple spaces.
  /// 4. Stripping optional courtesy prefixes ("please", "can you") and suffixes ("please").
  String normalize(String input) {
    if (input.trim().isEmpty) return '';

    String cleaned = input.toLowerCase();

    // Remove common punctuation
    cleaned = cleaned.replaceAll(RegExp(r'[.,\/#!$%\^&\*;:{}=\-_`~()?]'), ' ');

    // Collapse multiple whitespace
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Strip courteous filler prefixes for deliberate matching
    if (cleaned.startsWith('please ')) {
      cleaned = cleaned.substring(7).trim();
    } else if (cleaned.startsWith('can you please ')) {
      cleaned = cleaned.substring(15).trim();
    } else if (cleaned.startsWith('can you ')) {
      cleaned = cleaned.substring(8).trim();
    }

    // Strip courteous filler suffixes
    if (cleaned.endsWith(' please')) {
      cleaned = cleaned.substring(0, cleaned.length - 7).trim();
    }

    return cleaned;
  }

  /// Parses normalized input into a strongly-typed [VoiceCommand].
  VoiceCommand parse(String input) {
    final rawText = input.trim();
    final normalized = normalize(rawText);

    if (normalized.isEmpty) {
      return VoiceCommand(
        type: VoiceCommandType.unknown,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback:
            'No command detected. You can say send SMS, send email, or help.',
      );
    }

    if (_smsCommands.contains(normalized)) {
      return VoiceCommand(
        type: VoiceCommandType.sms,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback:
            'SMS command recognized. SMS composition is not available yet.',
      );
    }

    if (_emailCommands.contains(normalized)) {
      return VoiceCommand(
        type: VoiceCommandType.email,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback:
            'Email command recognized. Email composition is not available yet.',
      );
    }

    if (_helpCommands.contains(normalized)) {
      return VoiceCommand(
        type: VoiceCommandType.help,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback: 'Opening Help and Instructions dialog.',
      );
    }

    if (_repeatCommands.contains(normalized)) {
      return VoiceCommand(
        type: VoiceCommandType.repeatInstructions,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback: 'Repeating instructions.',
      );
    }

    if (_cancelCommands.contains(normalized)) {
      return VoiceCommand(
        type: VoiceCommandType.cancel,
        rawText: rawText,
        normalizedText: normalized,
        spokenFeedback: 'Interaction cancelled.',
      );
    }

    // Deliberate fallback for unrecognized commands
    return VoiceCommand(
      type: VoiceCommandType.unknown,
      rawText: rawText,
      normalizedText: normalized,
      spokenFeedback: 'Sorry, I did not recognize that command. You can say send SMS, send email, or help. Please try again.',
    );
  }
}
