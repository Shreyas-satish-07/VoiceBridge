import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contacts_service.dart';

class MockContactsRepo implements ContactsRepository {
  final List<ContactCandidate> contacts;
  MockContactsRepo(this.contacts);

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<ContactCandidate>> fetchContacts() async => contacts;
}

void main() {
  group('ContactsService Nearest Email Suggestions Tests', () {
    final contacts = [
      const ContactCandidate(
        id: '1',
        displayName: 'Rakesh Verma',
        phoneNumbers: [],
        emails: [
          LabeledValue(value: 'rakesh2005@gmail.com', label: 'Personal'),
          LabeledValue(value: 'rakesh.work@company.com', label: 'Work'),
        ],
      ),
      const ContactCandidate(
        id: '2',
        displayName: 'Shreyas Kumar',
        phoneNumbers: [],
        emails: [LabeledValue(value: 'shreyas@gmail.com', label: 'Personal')],
      ),
      const ContactCandidate(
        id: '3',
        displayName: 'John Smith',
        phoneNumbers: [],
        emails: [LabeledValue(value: 'john.smith@domain.org', label: 'Work')],
      ),
    ];

    late ContactsService service;

    setUp(() {
      service = ContactsService(repository: MockContactsRepo(contacts));
    });

    test('Suggests nearest saved email when speech slightly differs', () async {
      // User says "rakesh at gmail dot com" -> nearest is "rakesh2005@gmail.com"
      final suggestions = await service.suggestNearestEmails(
        'rakesh at gmail dot com',
      );
      expect(suggestions, isNotEmpty);
      expect(suggestions.first.email, 'rakesh2005@gmail.com');
      expect(suggestions.first.contactName, 'Rakesh Verma');
    });

    test('Suggests saved email based on contact name relevance', () async {
      // User says "rakesh" or "rakesh@yahoo.com" -> Rakesh Verma's emails suggested
      final suggestions = await service.suggestNearestEmails(
        'rakesh@yahoo.com',
      );
      expect(suggestions, isNotEmpty);
      final emails = suggestions.map((s) => s.email).toList();
      expect(emails, contains('rakesh2005@gmail.com'));
    });

    test('Limits suggestions to maximum 5 items', () async {
      final suggestions = await service.suggestNearestEmails(
        'test@example.com',
      );
      expect(suggestions.length, lessThanOrEqualTo(5));
    });

    test(
      'Returns empty suggestions when input is completely unrelated',
      () async {
        final suggestions = await service.suggestNearestEmails(
          'completelyunrelated123xyz@randomdomain.xyz',
        );
        expect(suggestions, isEmpty);
      },
    );
  });
}
