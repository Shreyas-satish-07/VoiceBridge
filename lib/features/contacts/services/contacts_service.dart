import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contact_matching_service.dart';
import 'package:voicebridge/features/contacts/services/email_normalizer.dart';

/// Representation of a nearest-match email suggestion retrieved from real device contacts.
class EmailSuggestion implements Comparable<EmailSuggestion> {
  final String email;
  final String? contactName;
  final String label;
  final double score;

  const EmailSuggestion({
    required this.email,
    this.contactName,
    required this.label,
    required this.score,
  });

  @override
  int compareTo(EmailSuggestion other) => other.score.compareTo(score);

  @override
  String toString() =>
      'EmailSuggestion(email: "$email", contact: "$contactName", score: $score)';
}

/// Contract for contact data retrieval, enabling seamless testing and mocking.
abstract class ContactsRepository {
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<void> openSettings();
  Future<List<ContactCandidate>> fetchContacts();
}

/// Production implementation of [ContactsRepository] using [FlutterContacts].
///
/// Fetches real device contacts while adhering strictly to privacy guidelines:
/// - Only [ContactProperty.phone] and [ContactProperty.email] are retrieved.
/// - Photos, thumbnails, notes, accounts, organizations and relations are omitted.
/// - No contact records are uploaded to external servers or logged.
class DeviceContactsRepository implements ContactsRepository {
  const DeviceContactsRepository();

  @override
  Future<bool> hasPermission() async {
    try {
      return await FlutterContacts.permissions.has(PermissionType.read);
    } catch (e) {
      debugPrint('DeviceContactsRepository.hasPermission error: $e');
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final status = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      return status == PermissionStatus.granted ||
          status == PermissionStatus.limited;
    } catch (e) {
      debugPrint('DeviceContactsRepository.requestPermission error: $e');
      return false;
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await FlutterContacts.permissions.openSettings();
    } catch (e) {
      debugPrint('DeviceContactsRepository.openSettings error: $e');
    }
  }

  @override
  Future<List<ContactCandidate>> fetchContacts() async {
    try {
      // Query device contacts requesting only phone and email properties
      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.phone, ContactProperty.email},
      );

      final List<ContactCandidate> candidates = [];
      for (final contact in contacts) {
        final name = contact.displayName?.trim() ?? '';
        if (name.isEmpty && contact.phones.isEmpty && contact.emails.isEmpty) {
          continue;
        }

        final phoneList = contact.phones.map((p) {
          final labelName = p.label.customLabel ?? p.label.label.name;
          return LabeledValue(value: p.number.trim(), label: labelName);
        }).toList();

        final emailList = contact.emails.map((e) {
          final labelName = e.label.customLabel ?? e.label.label.name;
          return LabeledValue(value: e.address.trim(), label: labelName);
        }).toList();

        candidates.add(
          ContactCandidate(
            id: contact.id ?? '',
            displayName: name.isNotEmpty ? name : 'Unnamed Contact',
            phoneNumbers: phoneList,
            emails: emailList,
          ),
        );
      }

      return candidates;
    } catch (e) {
      debugPrint('DeviceContactsRepository.fetchContacts error: $e');
      return [];
    }
  }
}

/// Service providing privacy-conscious contact retrieval and deterministic local search
/// for recipient identification in VoiceBridge.
class ContactsService {
  final ContactsRepository _repository;

  static final ContactsService _instance = ContactsService._internal();

  /// Default singleton instance using the device contact repository.
  static ContactsService get instance => _instance;

  ContactsService._internal() : _repository = const DeviceContactsRepository();

  /// Factory allowing injection of a mock or custom repository for testing.
  factory ContactsService({ContactsRepository? repository}) {
    if (repository != null) {
      return ContactsService._custom(repository);
    }
    return _instance;
  }

  ContactsService._custom(this._repository);

  /// Checks if contacts read permission has already been granted.
  Future<bool> checkPermission() => _repository.hasPermission();

  /// Prompts the native Android runtime permission dialog for read contacts.
  Future<bool> requestPermission() => _repository.requestPermission();

  /// Opens application system settings if permission was permanently denied.
  Future<void> openSettings() => _repository.openSettings();

  final ContactMatchingService _matchingService =
      const ContactMatchingService();

  /// Searches contacts deterministically on-device for the given [query] and [type].
  ///
  /// Uses [ContactMatchingService] supporting case-insensitivity, space-independence,
  /// repeated-character reduction, prefix/token matching, and length-sensitive fuzzy matching.
  Future<List<ContactCandidate>> searchContacts(
    String query,
    CommunicationType type,
  ) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final allContacts = await _repository.fetchContacts();
    return _matchingService.matchContacts(
      candidates: allContacts,
      rawQuery: cleanQuery,
      type: type,
    );
  }

  /// Retrieves up to 3 to 5 nearest saved contact email suggestions for a [rawInput] email address.
  ///
  /// Uses username similarity, domain matching, character sequence distance, and associated
  /// contact name relevance to score and rank genuine saved contact emails.
  Future<List<EmailSuggestion>> suggestNearestEmails(String rawInput) async {
    final normalizedInput = EmailNormalizer.normalize(rawInput);
    if (normalizedInput.isEmpty) return [];

    final allContacts = await _repository.fetchContacts();

    final inputParts = normalizedInput.split('@');
    final inputUser = inputParts[0];
    final inputDomain = inputParts.length > 1 ? inputParts[1] : '';

    final List<EmailSuggestion> suggestions = [];
    final Set<String> seenEmails = {};

    for (final contact in allContacts) {
      for (final email in contact.emails) {
        final savedEmailNorm = EmailNormalizer.normalize(email.value);
        if (savedEmailNorm.isEmpty) continue;

        // Skip exact matches
        if (savedEmailNorm == normalizedInput) {
          continue;
        }

        final savedParts = savedEmailNorm.split('@');
        final savedUser = savedParts[0];
        final savedDomain = savedParts.length > 1 ? savedParts[1] : '';

        // 1. Username edit distance & similarity
        final userDist = ContactMatchingService.levenshteinDistance(
          savedUser,
          inputUser,
        );
        final userMax = max(savedUser.length, inputUser.length);
        final userSim = userMax > 0 ? (1.0 - (userDist / userMax)) : 0.0;

        // 2. Domain similarity
        double domainBonus = 0.0;
        if (inputDomain.isNotEmpty && savedDomain.isNotEmpty) {
          if (inputDomain == savedDomain) {
            domainBonus = 0.25;
          } else {
            final domDist = ContactMatchingService.levenshteinDistance(
              savedDomain,
              inputDomain,
            );
            final domMax = max(savedDomain.length, inputDomain.length);
            final domSim = domMax > 0 ? (1.0 - (domDist / domMax)) : 0.0;
            if (domSim >= 0.7) domainBonus = domSim * 0.15;
          }
        }

        // 3. Contact name relevance (e.g. contact "Rakesh" matches user input "rakesh@...")
        double nameBonus = 0.0;
        final contactNameNorm = ContactMatchingService.removeWhitespace(
          ContactMatchingService.normalizeString(contact.displayName),
        );
        if (contactNameNorm.isNotEmpty && inputUser.isNotEmpty) {
          if (contactNameNorm.contains(inputUser) ||
              inputUser.contains(contactNameNorm)) {
            nameBonus = 0.25;
          }
        }

        // 4. Substring / prefix bonus
        double prefixBonus = 0.0;
        if (savedUser.startsWith(inputUser) ||
            inputUser.startsWith(savedUser)) {
          prefixBonus = 0.15;
        }

        final totalScore =
            (userSim * 0.50) + domainBonus + nameBonus + prefixBonus;

        // Relevance threshold: minimum 0.45 score
        if (totalScore >= 0.45) {
          if (seenEmails.add(savedEmailNorm)) {
            suggestions.add(
              EmailSuggestion(
                email: email.value.trim(),
                contactName: contact.displayName.trim().isNotEmpty
                    ? contact.displayName.trim()
                    : null,
                label: email.label,
                score: totalScore,
              ),
            );
          }
        }
      }
    }

    suggestions.sort();
    return suggestions.take(5).toList();
  }
}
