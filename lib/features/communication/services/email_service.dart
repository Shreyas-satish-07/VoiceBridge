import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

/// Result status of an attempt to open the system Email composer.
enum EmailLaunchStatus {
  success,
  noAppAvailable,
  invalidRecipient,
  emptyBody,
  launchFailed,
}

/// Detailed outcome of an Email launcher invocation.
class EmailLaunchResult {
  final EmailLaunchStatus status;
  final String statusMessage;
  final Uri? uri;

  const EmailLaunchResult({
    required this.status,
    required this.statusMessage,
    this.uri,
  });

  bool get isSuccess => status == EmailLaunchStatus.success;

  @override
  String toString() =>
      'EmailLaunchResult(status: $status, message: "$statusMessage")';
}

/// Abstract contract for launching Email URIs, enabling deterministic unit testing.
abstract class EmailLauncher {
  Future<bool> canLaunchEmail(Uri uri);
  Future<bool> launchEmail(Uri uri);
}

/// Production implementation of [EmailLauncher] using `url_launcher`.
class UrlLauncherEmailLauncher implements EmailLauncher {
  const UrlLauncherEmailLauncher();

  @override
  Future<bool> canLaunchEmail(Uri uri) async {
    try {
      return await canLaunchUrl(uri);
    } catch (e) {
      debugPrint('UrlLauncherEmailLauncher.canLaunchEmail error: $e');
      return false;
    }
  }

  @override
  Future<bool> launchEmail(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('UrlLauncherEmailLauncher.launchEmail error: $e');
      return false;
    }
  }
}

/// Service providing robust, compliant Android Email intent dispatching.
///
/// Encodes recipient, subject, and body into an RFC-compliant `mailto:` URI,
/// cleanly handling spaces, line breaks, Unicode characters, and special symbols.
class EmailService {
  final EmailLauncher _launcher;

  static EmailService? _instance;
  static EmailService get instance => _instance ??= EmailService();

  EmailService({EmailLauncher? launcher})
    : _launcher = launcher ?? const UrlLauncherEmailLauncher();

  /// Creates a standard, RFC-compliant mailto Uri.
  ///
  /// Cleans the email address and adds query parameters for subject and body.
  /// Standard `Uri(scheme: 'mailto', path: cleanEmail, queryParameters: ...)`
  /// handles URL-encoding of spaces, line breaks, punctuation, and Unicode symbols.
  static Uri createEmailUri({
    required String email,
    String? subject,
    String? body,
  }) {
    final cleanEmail = email.trim();
    final queryParams = <String, String>{};

    if (subject != null && subject.trim().isNotEmpty) {
      queryParams['subject'] = subject.trim();
    }
    if (body != null && body.trim().isNotEmpty) {
      queryParams['body'] = body.trim();
    }

    return Uri(
      scheme: 'mailto',
      path: cleanEmail,
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );
  }

  /// Validates confirmed recipient & content, then opens the real Android email client.
  Future<EmailLaunchResult> openEmailComposer({
    required String email,
    required String subject,
    required String body,
  }) async {
    // 1. Recipient validation
    if (!isValidEmail(email)) {
      return const EmailLaunchResult(
        status: EmailLaunchStatus.invalidRecipient,
        statusMessage:
            'Invalid recipient email address. Please check and try again.',
      );
    }

    // 2. Empty body validation
    if (body.trim().isEmpty) {
      return const EmailLaunchResult(
        status: EmailLaunchStatus.emptyBody,
        statusMessage: 'Cannot open composer with an empty body. Please dictate your message first.',
      );
    }

    // 3. Build mailto URI
    final mailtoUri = createEmailUri(
      email: email,
      subject: subject,
      body: body,
    );

    // 4. Check application availability
    final bool canLaunch = await _launcher.canLaunchEmail(mailtoUri);
    if (!canLaunch) {
      return const EmailLaunchResult(
        status: EmailLaunchStatus.noAppAvailable,
        statusMessage: 'No email application is available on this device to handle email composition.',
      );
    }

    // 5. Launch intent
    try {
      final launched = await _launcher.launchEmail(mailtoUri);
      if (launched) {
        return EmailLaunchResult(
          status: EmailLaunchStatus.success,
          statusMessage: 'Email application opened. Review the email and use its Send button to complete sending.',
          uri: mailtoUri,
        );
      } else {
        return const EmailLaunchResult(
          status: EmailLaunchStatus.launchFailed,
          statusMessage:
              'Failed to open the email application. Please try again.',
        );
      }
    } catch (e) {
      debugPrint('EmailService.openEmailComposer launch error: $e');
      return EmailLaunchResult(
        status: EmailLaunchStatus.launchFailed,
        statusMessage: 'Error opening email application: ${e.toString()}',
      );
    }
  }
}
