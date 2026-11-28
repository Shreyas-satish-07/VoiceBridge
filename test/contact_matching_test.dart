import 'package:flutter_test/flutter_test.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contact_matching_service.dart';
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
  group('ContactMatchingService String Normalization Tests', () {
    test('Whitespace removal works across multiple words and spaces', () {
      expect(
        ContactMatchingService.removeWhitespace('Crazy shit'),
        'Crazyshit',
      );
      expect(
        ContactMatchingService.removeWhitespace('Shreyas Kumar'),
        'ShreyasKumar',
      );
      expect(ContactMatchingService.removeWhitespace('  A B C  '), 'ABC');
      expect(ContactMatchingService.removeWhitespace(''), '');
    });

    test('collapseRepeatedChars collapses 3 or more repeated characters', () {
      expect(
        ContactMatchingService.collapseRepeatedChars('Rakeshhhhhhhh'),
        'Rakesh',
      );
      expect(ContactMatchingService.collapseRepeatedChars('Aaaaaarav'), 'Arav');
      expect(ContactMatchingService.collapseRepeatedChars('Papppa'), 'Papa');
      // Exactly 2 repeated chars are preserved by collapseRepeatedChars
      expect(ContactMatchingService.collapseRepeatedChars('Pappa'), 'Pappa');
    });

    test('collapseAllDuplicates collapses 2 or more repeated characters', () {
      expect(ContactMatchingService.collapseAllDuplicates('Pappa'), 'Papa');
      expect(ContactMatchingService.collapseAllDuplicates('Papa'), 'Papa');
      expect(
        ContactMatchingService.collapseAllDuplicates('Rakeshhhhhhhh'),
        'Rakesh',
      );
      expect(ContactMatchingService.collapseAllDuplicates('Aaaaaarav'), 'Arav');
    });

    test('Levenshtein distance calculation', () {
      expect(
        ContactMatchingService.levenshteinDistance('Abishek', 'Abhishek'),
        1,
      );
      expect(ContactMatchingService.levenshteinDistance('Rahul', 'Rahul'), 0);
      expect(
        ContactMatchingService.levenshteinDistance('kitten', 'sitting'),
        3,
      );
      expect(ContactMatchingService.levenshteinDistance('', 'test'), 4);
    });

    test('normalizeString strips diacritics, punctuation, and trims', () {
      expect(
        ContactMatchingService.normalizeString('  Dr. Rakesh, Ph.D.!  '),
        'dr rakesh ph d',
      );
      expect(ContactMatchingService.normalizeString('José'), 'jose');
    });
  });

  group('ContactMatchingService Tiered Matching Tests', () {
    const candidateCrazy = ContactCandidate(
      id: '1',
      displayName: 'Crazyshit',
      phoneNumbers: [LabeledValue(value: '9876543210', label: 'Mobile')],
      emails: [],
    );

    const candidatePappa = ContactCandidate(
      id: '2',
      displayName: 'Pappa',
      phoneNumbers: [LabeledValue(value: '9876543211', label: 'Mobile')],
      emails: [],
    );

    const candidateRakesh = ContactCandidate(
      id: '3',
      displayName: 'Rakesh',
      phoneNumbers: [LabeledValue(value: '9876543212', label: 'Mobile')],
      emails: [],
    );

    const candidateAbhishek = ContactCandidate(
      id: '4',
      displayName: 'Abhishek',
      phoneNumbers: [LabeledValue(value: '9876543213', label: 'Mobile')],
      emails: [],
    );

    const candidateShreyasKumar = ContactCandidate(
      id: '5',
      displayName: 'Shreyas Kumar',
      phoneNumbers: [LabeledValue(value: '9876543214', label: 'Mobile')],
      emails: [],
    );

    const allCandidates = [
      candidateCrazy,
      candidatePappa,
      candidateRakesh,
      candidateAbhishek,
      candidateShreyasKumar,
    ];

    const matchingService = ContactMatchingService();

    test('Whitespace-independent match: "Crazy shit" finds "Crazyshit"', () {
      final matches = matchingService.matchContacts(
        candidates: allCandidates,
        rawQuery: 'Crazy shit',
        type: CommunicationType.sms,
      );
      expect(matches, isNotEmpty);
      expect(matches.first.displayName, 'Crazyshit');
    });

    test(
      'Whitespace-independent match: "ShreyasKumar" finds "Shreyas Kumar"',
      () {
        final matches = matchingService.matchContacts(
          candidates: allCandidates,
          rawQuery: 'ShreyasKumar',
          type: CommunicationType.sms,
        );
        expect(matches, isNotEmpty);
        expect(matches.first.displayName, 'Shreyas Kumar');
      },
    );

    test('Repeated character match: "Papa" finds "Pappa"', () {
      final matches = matchingService.matchContacts(
        candidates: allCandidates,
        rawQuery: 'Papa',
        type: CommunicationType.sms,
      );
      expect(matches, isNotEmpty);
      expect(matches.first.displayName, 'Pappa');
    });

    test('Elongated character match: "Rakeshhhhhhhh" finds "Rakesh"', () {
      final matches = matchingService.matchContacts(
        candidates: allCandidates,
        rawQuery: 'Rakeshhhhhhhh',
        type: CommunicationType.sms,
      );
      expect(matches, isNotEmpty);
      expect(matches.first.displayName, 'Rakesh');
    });

    test('Fuzzy length-sensitive match: "Abishek" finds "Abhishek"', () {
      final matches = matchingService.matchContacts(
        candidates: allCandidates,
        rawQuery: 'Abishek',
        type: CommunicationType.sms,
      );
      expect(matches, isNotEmpty);
      expect(matches.first.displayName, 'Abhishek');
    });

    test('Unrelated query produces no match', () {
      final matches = matchingService.matchContacts(
        candidates: allCandidates,
        rawQuery: 'Zack',
        type: CommunicationType.sms,
      );
      expect(matches, isEmpty);
    });

    test('Exact match strictly prioritised above approximate match', () {
      const candidateExact = ContactCandidate(
        id: '10',
        displayName: 'Abhishek',
        phoneNumbers: [LabeledValue(value: '111', label: 'Mobile')],
        emails: [],
      );
      const candidateApprox = ContactCandidate(
        id: '11',
        displayName: 'Abhishekh',
        phoneNumbers: [LabeledValue(value: '222', label: 'Mobile')],
        emails: [],
      );

      final matches = matchingService.matchContacts(
        candidates: [candidateApprox, candidateExact],
        rawQuery: 'Abhishek',
        type: CommunicationType.sms,
      );

      expect(matches.first.displayName, 'Abhishek');
    });
  });

  group('ContactsService with Real-World Matching Fixtures', () {
    final contacts = [
      const ContactCandidate(
        id: '1',
        displayName: 'Crazyshit',
        phoneNumbers: [LabeledValue(value: '+919999900001', label: 'Mobile')],
        emails: [],
      ),
      const ContactCandidate(
        id: '2',
        displayName: 'Pappa',
        phoneNumbers: [LabeledValue(value: '+919999900002', label: 'Mobile')],
        emails: [],
      ),
      const ContactCandidate(
        id: '3',
        displayName: 'Abhishek Kumar',
        phoneNumbers: [LabeledValue(value: '+919999900003', label: 'Mobile')],
        emails: [],
      ),
      const ContactCandidate(
        id: '4',
        displayName: 'Rakesh',
        phoneNumbers: [LabeledValue(value: '+919999900004', label: 'Mobile')],
        emails: [],
      ),
    ];

    late ContactsService service;

    setUp(() {
      service = ContactsService(repository: MockContactsRepo(contacts));
    });

    test('Searching "Crazy shit" finds "Crazyshit"', () async {
      final results = await service.searchContacts(
        'Crazy shit',
        CommunicationType.sms,
      );
      expect(results, isNotEmpty);
      expect(results.first.displayName, 'Crazyshit');
    });

    test('Searching "Papa" finds "Pappa"', () async {
      final results = await service.searchContacts(
        'Papa',
        CommunicationType.sms,
      );
      expect(results, isNotEmpty);
      expect(results.first.displayName, 'Pappa');
    });

    test('Searching "Rakeshhhhh" finds "Rakesh"', () async {
      final results = await service.searchContacts(
        'Rakeshhhhh',
        CommunicationType.sms,
      );
      expect(results, isNotEmpty);
      expect(results.first.displayName, 'Rakesh');
    });

    test('Searching "Abishek" finds "Abhishek Kumar"', () async {
      final results = await service.searchContacts(
        'Abishek',
        CommunicationType.sms,
      );
      expect(results, isNotEmpty);
      expect(results.first.displayName, 'Abhishek Kumar');
    });
  });
}
