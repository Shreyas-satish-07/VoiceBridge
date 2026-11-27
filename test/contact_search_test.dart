import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contacts_service.dart';

/// Fictional test repository providing deterministic fixtures for automated testing.
class MockContactsRepository implements ContactsRepository {
  bool permissionGranted;
  final List<ContactCandidate> fixtureContacts;

  MockContactsRepository({
    this.permissionGranted = true,
    required this.fixtureContacts,
  });

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<ContactCandidate>> fetchContacts() async => fixtureContacts;
}

void main() {
  group('Recipient Models and Helper Tests', () {
    test('Phone number normalization and E.164 validation', () {
      expect(normalizePhoneNumber('  +91 98765-43210  '), '+919876543210');
      expect(normalizePhoneNumber('(555) 123-4567'), '5551234567');
      expect(normalizePhoneNumber(''), '');

      // E.164 length check (7 to 15 digits)
      expect(isValidPhoneNumber('+919876543210'), isTrue);
      expect(isValidPhoneNumber('9876543210'), isTrue);
      expect(isValidPhoneNumber('1234567'), isTrue); // 7 digits
      expect(isValidPhoneNumber('12345'), isFalse); // < 7 digits
      expect(isValidPhoneNumber('1234567890123456'), isFalse); // > 15 digits
      expect(isValidPhoneNumber('not-a-number'), isFalse);
    });

    test('Phone number speech formatting generates digit-by-digit spacing', () {
      final formatted = formatPhoneNumberForSpeech('+91 987');
      expect(formatted, 'plus 9 1 9 8 7');

      final plain = formatPhoneNumberForSpeech('55512');
      expect(plain, '5 5 5 1 2');
    });

    test('Email normalization and validation', () {
      expect(normalizeEmail('  alex at example dot com  '), 'alex@example.com');
      expect(
        normalizeEmail('support at the rate of company dot org'),
        'support@company.org',
      );

      expect(isValidEmail('alex@example.com'), isTrue);
      expect(isValidEmail('user.name+tag@domain.co.in'), isTrue);
      expect(isValidEmail('invalid-email'), isFalse);
      expect(isValidEmail('@nodomain.com'), isFalse);
      expect(isValidEmail('no-at-sign.com'), isFalse);
    });

    test('Email speech formatting generates clear spoken articulators', () {
      final formatted = formatEmailForSpeech('alex@example.com');
      expect(formatted, 'alex at example dot com');
    });

    test('ConfirmedRecipient generates explicit confirmation read-backs', () {
      const smsRecipient = ConfirmedRecipient(
        type: CommunicationType.sms,
        displayName: 'Aarav Patel',
        destination: '+919876543210',
        label: 'Mobile',
      );

      final smsPrompt = smsRecipient.spokenConfirmationPrompt();
      expect(smsPrompt, contains('You selected Aarav Patel'));
      expect(
        smsPrompt,
        contains('The phone number is plus 9 1 9 8 7 6 5 4 3 2 1 0'),
      );
      expect(
        smsPrompt,
        contains('Is this correct? Say yes to confirm, or no to change.'),
      );

      const emailRecipient = ConfirmedRecipient(
        type: CommunicationType.email,
        displayName: 'Priya Sharma',
        destination: 'priya@example.com',
        label: 'Work',
      );

      final emailPrompt = emailRecipient.spokenConfirmationPrompt();
      expect(emailPrompt, contains('You selected Priya Sharma'));
      expect(
        emailPrompt,
        contains('The email address is priya at example dot com'),
      );
      expect(
        emailPrompt,
        contains('Is this correct? Say yes to confirm, or no to change.'),
      );
    });
  });

  group('ContactsService Deterministic Search Tests', () {
    final fictionalContacts = [
      const ContactCandidate(
        id: '1',
        displayName: 'Rahul Kumar',
        phoneNumbers: [
          LabeledValue(value: '+919876543210', label: 'Mobile'),
          LabeledValue(value: '+919876543211', label: 'Work'),
        ],
        emails: [LabeledValue(value: 'rahul.kumar@example.com', label: 'Work')],
      ),
      const ContactCandidate(
        id: '2',
        displayName: 'Rahul Sharma',
        phoneNumbers: [LabeledValue(value: '+919876543222', label: 'Mobile')],
        emails: [], // No email
      ),
      const ContactCandidate(
        id: '3',
        displayName: 'Aarav Patel',
        phoneNumbers: [LabeledValue(value: '+919876543333', label: 'Mobile')],
        emails: [LabeledValue(value: 'aarav@example.com', label: 'Personal')],
      ),
      const ContactCandidate(
        id: '4',
        displayName: 'Priya Sen',
        phoneNumbers: [], // No phone
        emails: [LabeledValue(value: 'priya@example.com', label: 'Personal')],
      ),
    ];

    late ContactsService service;

    setUp(() {
      service = ContactsService(
        repository: MockContactsRepository(
          permissionGranted: true,
          fixtureContacts: fictionalContacts,
        ),
      );
    });

    test('Exact full-name match ranks first', () async {
      final results = await service.searchContacts(
        'Rahul Kumar',
        CommunicationType.sms,
      );
      expect(results.isNotEmpty, isTrue);
      expect(results.first.displayName, 'Rahul Kumar');
      expect(results.first.phoneNumbers.length, 2);
    });

    test('Token match returns all matching names', () async {
      final results = await service.searchContacts(
        'Rahul',
        CommunicationType.sms,
      );
      // Both Rahul Kumar and Rahul Sharma have phone numbers
      expect(results.length, 2);
      final names = results.map((c) => c.displayName).toList();
      expect(names, containsAll(['Rahul Kumar', 'Rahul Sharma']));
    });

    test('Prefix match finds contacts matching starting letters', () async {
      final results = await service.searchContacts(
        'Aar',
        CommunicationType.sms,
      );
      expect(results.length, 1);
      expect(results.first.displayName, 'Aarav Patel');
    });

    test('Filters contacts by communication channel', () async {
      // Priya Sen has email but NO phone number -> should not appear in SMS search
      final smsResults = await service.searchContacts(
        'Priya',
        CommunicationType.sms,
      );
      expect(smsResults.isEmpty, isTrue);

      // Priya Sen SHOULD appear in Email search
      final emailResults = await service.searchContacts(
        'Priya',
        CommunicationType.email,
      );
      expect(emailResults.length, 1);
      expect(emailResults.first.displayName, 'Priya Sen');

      // Rahul Sharma has phone but NO email -> should not appear in Email search
      final rahulEmailResults = await service.searchContacts(
        'Rahul Sharma',
        CommunicationType.email,
      );
      expect(rahulEmailResults.isEmpty, isTrue);
    });

    test('Returns empty list when query does not match any contact', () async {
      final results = await service.searchContacts(
        'NonExistentPerson',
        CommunicationType.sms,
      );
      expect(results.isEmpty, isTrue);
    });

    test('Returns empty list for empty or whitespace query', () async {
      final results = await service.searchContacts(
        '   ',
        CommunicationType.sms,
      );
      expect(results.isEmpty, isTrue);
    });
  });
}
