/// Detailed syntax validation outcome for a normalized email address.
class EmailValidationResult {
  final String rawInput;
  final String normalizedEmail;
  final bool isValid;
  final String? errorMessage;

  const EmailValidationResult({
    required this.rawInput,
    required this.normalizedEmail,
    required this.isValid,
    this.errorMessage,
  });

  @override
  String toString() =>
      'EmailValidationResult(valid: $isValid, email: "$normalizedEmail", error: "$errorMessage")';
}

/// Service providing intelligent email address normalization, spoken punctuation resolution,
/// digit conversion, and rigorous syntax validation for VoiceBridge.
class EmailNormalizer {
  const EmailNormalizer._();

  static const Map<String, String> _numberWords = {
    'zero': '0',
    'one': '1',
    'two': '2',
    'three': '3',
    'four': '4',
    'five': '5',
    'six': '6',
    'seven': '7',
    'eight': '8',
    'nine': '9',
  };

  /// Normalizes spoken or typed email strings into clean, standard email addresses.
  ///
  /// Converts:
  /// - Spoken "at sign", "at the rate of", "at the rate", "at" -> "@"
  /// - Spoken "dot", "period" -> "."
  /// - Spoken "underscore" -> "_"
  /// - Spoken "dash", "hyphen" -> "-"
  /// - Spoken "plus" -> "+"
  /// - Spoken digit words ("two zero zero five") -> "2005"
  /// - Strips unintended whitespace while preserving valid characters
  static String normalize(String rawInput) {
    if (rawInput.trim().isEmpty) return '';

    String text = rawInput.trim().toLowerCase();

    // 1. Spoken number words conversion (e.g. "two zero zero five" -> "2 0 0 5")
    _numberWords.forEach((word, digit) {
      text = text.replaceAll(RegExp(r'\b' + word + r'\b'), digit);
    });

    // 2. Handle double and triple digit prefixes (e.g. "double zero" -> "00")
    text = text.replaceAllMapped(
      RegExp(r'\bdouble\s*([0-9])\b'),
      (m) => '${m.group(1)}${m.group(1)}',
    );
    text = text.replaceAllMapped(
      RegExp(r'\btriple\s*([0-9])\b'),
      (m) => '${m.group(1)}${m.group(1)}${m.group(1)}',
    );

    // 3. Spoken punctuation & symbols
    // "underscore" -> "_"
    text = text.replaceAll(RegExp(r'\s*\bunderscore\b\s*'), '_');

    // "hyphen" / "dash" -> "-"
    text = text.replaceAll(RegExp(r'\s*\b(?:hyphen|dash)\b\s*'), '-');

    // "plus" -> "+"
    text = text.replaceAll(RegExp(r'\s*\bplus\b\s*'), '+');

    // "dot" / "period" -> "."
    text = text.replaceAll(RegExp(r'\s*\b(?:dot|period)\b\s*'), '.');

    // "at sign" / "at the rate of" / "at the rate" / "at" -> "@"
    // Only convert if string does not already contain a literal '@'
    if (!text.contains('@')) {
      text = text.replaceAll(
        RegExp(r'\s*(?:at\s*the\s*rate\s*of|at\s*the\s*rate|at\s*sign)\s*'),
        '@',
      );
      // Fallback to standalone "at" surrounded by whitespace or at start/end
      text = text.replaceAll(RegExp(r'\s+at\s+'), '@');
      text = text.replaceAll(RegExp(r'^at\s+'), '@');
      text = text.replaceAll(RegExp(r'\s+at$'), '@');
    }

    // 4. Strip all remaining internal whitespace
    text = text.replaceAll(RegExp(r'\s+'), '');

    return text;
  }

  /// Validates the syntax of an email address.
  static EmailValidationResult validate(String rawInput) {
    final normalized = normalize(rawInput);

    if (normalized.isEmpty) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: '',
        isValid: false,
        errorMessage: 'Email address cannot be empty.',
      );
    }

    // 1. Check '@' separator presence and count
    final atCount = '@'.allMatches(normalized).length;
    if (atCount == 0) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Missing "@" symbol in email address.',
      );
    }
    if (atCount > 1) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Multiple "@" symbols detected in email address.',
      );
    }

    // 2. Split username and domain
    final parts = normalized.split('@');
    final localPart = parts[0];
    final domainPart = parts[1];

    if (localPart.isEmpty) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email is missing the username before "@".',
      );
    }

    if (domainPart.isEmpty) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email is missing the domain after "@".',
      );
    }

    // 3. Local part validation
    if (localPart.startsWith('.') || localPart.endsWith('.')) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email username cannot start or end with a period.',
      );
    }

    if (localPart.contains('..')) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email contains consecutive periods.',
      );
    }

    // 4. Domain part validation
    if (!domainPart.contains('.')) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email domain must contain a period (e.g. .com).',
      );
    }

    if (domainPart.startsWith('.') || domainPart.endsWith('.')) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email domain cannot start or end with a period.',
      );
    }

    if (domainPart.contains('..')) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email domain contains consecutive periods.',
      );
    }

    final tld = domainPart.split('.').last;
    if (tld.length < 2) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Email domain extension must be at least 2 characters.',
      );
    }

    // 5. Standard RFC 5322 compliant syntax regex check
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9.!#$%&’*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$',
    );

    if (!emailRegex.hasMatch(normalized)) {
      return EmailValidationResult(
        rawInput: rawInput,
        normalizedEmail: normalized,
        isValid: false,
        errorMessage: 'Invalid email address syntax.',
      );
    }

    return EmailValidationResult(
      rawInput: rawInput,
      normalizedEmail: normalized,
      isValid: true,
      errorMessage: null,
    );
  }

  /// Formats an email address for natural, clear spoken Text-to-Speech articulation.
  ///
  /// Separates numbers, underscores, dots, and '@' symbols so the speech synthesizer
  /// reads each component clearly.
  static String formatForSpeech(String email) {
    final normalized = normalize(email);
    if (normalized.isEmpty) return '';

    final parts = normalized.split('@');
    final local = parts[0];
    final domain = parts.length > 1 ? parts[1] : '';

    String formatSegment(String seg) {
      final buffer = StringBuffer();
      for (int i = 0; i < seg.length; i++) {
        final char = seg[i];
        if (char == '.') {
          buffer.write(' dot ');
        } else if (char == '_') {
          buffer.write(' underscore ');
        } else if (char == '-') {
          buffer.write(' hyphen ');
        } else if (char == '+') {
          buffer.write(' plus ');
        } else if (RegExp(r'\d').hasMatch(char)) {
          buffer.write(' $char ');
        } else {
          buffer.write(char);
        }
      }
      return buffer.toString();
    }

    final spokenLocal = formatSegment(local)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final spokenDomain = formatSegment(domain)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (domain.isNotEmpty) {
      return '$spokenLocal at $spokenDomain';
    }
    return spokenLocal;
  }
}
