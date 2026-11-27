import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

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

  /// Searches contacts deterministically on-device for the given [query] and [type].
  ///
  /// Matching strategy:
  /// 1. Exact full-name match (e.g. "Rahul Kumar" matches "Rahul Kumar").
  /// 2. Exact token match (e.g. "Rahul" matches "Rahul Kumar" or "Rahul Sharma").
  /// 3. Prefix token match (e.g. "Rah" matches "Rahul").
  /// 4. Substring match anywhere in the display name.
  ///
  /// Only returns contacts that have at least one valid destination for [type].
  Future<List<ContactCandidate>> searchContacts(
    String query,
    CommunicationType type,
  ) async {
    final cleanQuery = query.trim().toLowerCase();
    if (cleanQuery.isEmpty) return [];

    // Fresh retrieval ensures newly added or edited contacts are immediately reflected
    final allContacts = await _repository.fetchContacts();

    // Filter by destination availability (must have phone for SMS or email for Email)
    final eligible = allContacts.where((c) => c.hasDestination(type)).toList();

    final List<ContactCandidate> exactMatches = [];
    final List<ContactCandidate> tokenMatches = [];
    final List<ContactCandidate> prefixMatches = [];
    final List<ContactCandidate> substringMatches = [];

    final queryWords = cleanQuery
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    for (final contact in eligible) {
      final nameLower = contact.displayName.toLowerCase().trim();
      final nameWords = nameLower
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();

      // 1. Exact full-name match
      if (nameLower == cleanQuery) {
        exactMatches.add(contact);
        continue;
      }

      // 2. Exact token match:
      // If query is a single word (e.g. "Rahul"), matches any contact with that token.
      // If query has multiple words (e.g. "Rahul Kumar"), requires all query words to be present.
      final bool hasTokenMatch = queryWords.length == 1
          ? nameWords.any((w) => w == cleanQuery)
          : queryWords.every((qw) => nameWords.contains(qw));
      if (hasTokenMatch) {
        tokenMatches.add(contact);
        continue;
      }

      // 3. Prefix match:
      final bool hasPrefixMatch = queryWords.length == 1
          ? nameWords.any((w) => w.startsWith(cleanQuery)) ||
                nameLower.startsWith(cleanQuery)
          : nameLower.startsWith(cleanQuery);
      if (hasPrefixMatch) {
        prefixMatches.add(contact);
        continue;
      }

      // 4. Substring match
      if (nameLower.contains(cleanQuery)) {
        substringMatches.add(contact);
      }
    }

    // Sort alphabetically within tiers
    int compareByName(ContactCandidate a, ContactCandidate b) =>
        a.displayName.compareTo(b.displayName);

    exactMatches.sort(compareByName);
    tokenMatches.sort(compareByName);
    prefixMatches.sort(compareByName);
    substringMatches.sort(compareByName);

    // Merge ranked results while preserving deduplication
    final Set<String> seenIds = {};
    final List<ContactCandidate> results = [];

    for (final c in [
      ...exactMatches,
      ...tokenMatches,
      ...prefixMatches,
      ...substringMatches,
    ]) {
      if (seenIds.add(c.id)) {
        results.add(c);
      }
    }

    return results;
  }
}
