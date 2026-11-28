import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

/// Result status of an attempt to open the system SMS composer.
enum SmsLaunchStatus {
  success,
  noAppAvailable,
  invalidRecipient,
  emptyMessage,
  launchFailed,
}

/// Detailed outcome of an SMS launcher invocation.
class SmsLaunchResult {
  final SmsLaunchStatus status;
  final String statusMessage;
  final Uri? uri;

  const SmsLaunchResult({
    required this.status,
    required this.statusMessage,
    this.uri,
  });

  bool get isSuccess => status == SmsLaunchStatus.success;

  @override
  String toString() =>
      'SmsLaunchResult(status: $status, message: "$statusMessage")';
}

/// Abstract contract for launching SMS URIs, enabling deterministic unit testing.
abstract class SmsLauncher {
  Future<bool> canLaunchSms(Uri uri);
  Future<bool> launchSms(Uri uri);
}

/// Production implementation of [SmsLauncher] using `url_launcher`.
class UrlLauncherSmsLauncher implements SmsLauncher {
  const UrlLauncherSmsLauncher();

  @override
  Future<bool> canLaunchSms(Uri uri) async {
    try {
      return await canLaunchUrl(uri);
    } catch (e) {
      debugPrint('UrlLauncherSmsLauncher.canLaunchSms error: $e');
      return false;
    }
  }

  @override
  Future<bool> launchSms(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('UrlLauncherSmsLauncher.launchSms error: $e');
      return false;
    }
  }
}

/// Service providing robust, compliant Android SMS intent dispatching.
///
/// Preserves international country codes, spaces, line breaks, Unicode characters,
/// punctuation, and special characters through RFC-compliant URI encoding.
class SmsService {
  final SmsLauncher _launcher;

  static SmsService? _instance;
  static SmsService get instance => _instance ??= SmsService();

  SmsService({SmsLauncher? launcher})
    : _launcher = launcher ?? const UrlLauncherSmsLauncher();

  /// Creates a standard, RFC-compliant SMS Uri.
  ///
  /// Cleans the phone number while strictly preserving leading '+' for international country codes.
  /// Standard `Uri(scheme: scheme, path: cleanPhone, queryParameters: {'body': message})`
  /// automatically encodes special characters, question marks, ampersands, spaces, line breaks, and Unicode.
  static Uri createSmsUri({
    required String phoneNumber,
    required String message,
    String scheme = 'smsto',
  }) {
    final trimmed = phoneNumber.trim();
    final bool hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    final cleanPhone = hasPlus ? '+$digits' : digits;

    return Uri(
      scheme: scheme,
      path: cleanPhone,
      queryParameters: message.isNotEmpty ? {'body': message} : null,
    );
  }

  /// Validates confirmed recipient & message, then opens the real Android SMS composer.
  Future<SmsLaunchResult> openSmsComposer({
    required String phoneNumber,
    required String message,
  }) async {
    // 1. Recipient validation
    if (!isValidPhoneNumber(phoneNumber)) {
      return const SmsLaunchResult(
        status: SmsLaunchStatus.invalidRecipient,
        statusMessage:
            'Invalid recipient phone number. Please check and try again.',
      );
    }

    // 2. Empty message validation
    if (message.trim().isEmpty) {
      return const SmsLaunchResult(
        status: SmsLaunchStatus.emptyMessage,
        statusMessage: 'Cannot open composer with an empty message. Please dictate your message first.',
      );
    }

    // 3. Build URI with 'smsto' scheme (preferred on Android for SMS-specific target)
    final smstoUri = createSmsUri(
      phoneNumber: phoneNumber,
      message: message,
      scheme: 'smsto',
    );

    // 4. Check availability
    bool canLaunch = await _launcher.canLaunchSms(smstoUri);
    Uri targetUri = smstoUri;

    // Fallback to 'sms' scheme if 'smsto' is not registered
    if (!canLaunch) {
      final smsUri = createSmsUri(
        phoneNumber: phoneNumber,
        message: message,
        scheme: 'sms',
      );
      if (await _launcher.canLaunchSms(smsUri)) {
        canLaunch = true;
        targetUri = smsUri;
      }
    }

    // 5. Launch intent
    try {
      final launched = await _launcher.launchSms(targetUri);
      if (launched) {
        return SmsLaunchResult(
          status: SmsLaunchStatus.success,
          statusMessage: 'Messaging application opened. Review the message and use its Send button to complete sending.',
          uri: targetUri,
        );
      }
    } catch (e) {
      debugPrint('SmsService.openSmsComposer launch error: $e');
    }

    if (!canLaunch) {
      return const SmsLaunchResult(
        status: SmsLaunchStatus.noAppAvailable,
        statusMessage:
            'No compatible SMS messaging application found on this device.',
      );
    }

    return const SmsLaunchResult(
      status: SmsLaunchStatus.launchFailed,
      statusMessage: 'Failed to open messaging application. Your draft has been preserved.',
    );
  }
}
