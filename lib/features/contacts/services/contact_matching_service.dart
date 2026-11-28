import 'dart:math';

import 'package:voicebridge/features/contacts/models/recipient.dart';

/// Tier categories for contact search matching, strictly prioritizing exact matches
/// over approximate matches.
enum MatchTier {
  exactOriginal, // Rank 1: Case-insensitive match on original string
  exactNormalized, // Rank 2: Match after punctuation & whitespace trimming
  whitespaceIndependent, // Rank 3: Match ignoring spaces ("Crazyshit" vs "Crazy shit")
  repeatedCharacter, // Rank 4: Match after collapsing runs ("Pappa" vs "Papa", "Rakeshhhh" vs "Rakesh")
  tokenOrPrefix, // Rank 5: Token match or prefix match ("Rahul" in "Rahul Kumar")
  fuzzyMatch, // Rank 6: High-confidence edit-distance match ("Abishek" vs "Abhishek")
}

/// Evaluated match result for a contact candidate.
class ContactMatchResult implements Comparable<ContactMatchResult> {
  final ContactCandidate candidate;
  final MatchTier tier;
  final double score;

  const ContactMatchResult({
    required this.candidate,
    required this.tier,
    required this.score,
  });

  @override
  int compareTo(ContactMatchResult other) {
    // 1. Primary sort: match tier (lower index = higher priority)
    final tierComparison = tier.index.compareTo(other.tier.index);
    if (tierComparison != 0) return tierComparison;

    // 2. Secondary sort: score descending
    final scoreComparison = other.score.compareTo(score);
    if (scoreComparison != 0) return scoreComparison;

    // 3. Tertiary sort: alphabetical by display name
    return candidate.displayName.compareTo(other.candidate.displayName);
  }
}

/// Service providing intelligent, local, deterministic contact matching.
///
/// Supports case-insensitive comparison, whitespace independence, punctuation removal,
/// repeated-character reduction, token/prefix matching, and length-sensitive fuzzy matching.
class ContactMatchingService {
  const ContactMatchingService();

  /// Matches a list of [candidates] against a [rawQuery] for a given [type].
  ///
  /// Returns a ranked, deduplicated list of candidates where exact matches strictly
  /// precede approximate or fuzzy matches.
  List<ContactCandidate> matchContacts({
    required List<ContactCandidate> candidates,
    required String rawQuery,
    required CommunicationType type,
  }) {
    final query = rawQuery.trim();
    if (query.isEmpty) return [];

    // Filter to candidates possessing at least one destination for the channel
    final eligible = candidates.where((c) => c.hasDestination(type)).toList();
    if (eligible.isEmpty) return [];

    final List<ContactMatchResult> matchResults = [];

    final normalizedQuery = normalizeString(query);
    final noSpaceQuery = removeWhitespace(normalizedQuery);
    final collapsedQuery = collapseRepeatedChars(normalizedQuery);
    final singleCharQuery = collapseAllDuplicates(normalizedQuery);

    for (final candidate in eligible) {
      final name = candidate.displayName;
      final match = evaluateMatch(
        candidate: candidate,
        name: name,
        rawQuery: query,
        normalizedQuery: normalizedQuery,
        noSpaceQuery: noSpaceQuery,
        collapsedQuery: collapsedQuery,
        singleCharQuery: singleCharQuery,
      );

      if (match != null) {
        matchResults.add(match);
      }
    }

    matchResults.sort();

    // Deduplicate candidates preserving highest rank order
    final Set<String> seenIds = {};
    final List<ContactCandidate> rankedList = [];

    for (final res in matchResults) {
      if (seenIds.add(res.candidate.id)) {
        rankedList.add(res.candidate);
      }
    }

    return rankedList;
  }

  /// Evaluates an individual candidate against query representations across tiers.
  ContactMatchResult? evaluateMatch({
    required ContactCandidate candidate,
    required String name,
    required String rawQuery,
    required String normalizedQuery,
    required String noSpaceQuery,
    required String collapsedQuery,
    required String singleCharQuery,
  }) {
    final lowerName = name.toLowerCase().trim();
    final lowerQuery = rawQuery.toLowerCase().trim();

    // --- Tier 1: Exact Original Match ---
    if (lowerName == lowerQuery) {
      return ContactMatchResult(
        candidate: candidate,
        tier: MatchTier.exactOriginal,
        score: 1000.0,
      );
    }

    final normName = normalizeString(name);

    // --- Tier 2: Exact Normalized Match ---
    if (normName == normalizedQuery) {
      return ContactMatchResult(
        candidate: candidate,
        tier: MatchTier.exactNormalized,
        score: 900.0,
      );
    }

    final noSpaceName = removeWhitespace(normName);

    // --- Tier 3: Whitespace-Independent Match ---
    // Handles "Crazyshit" vs "Crazy shit", "ShreyasKumar" vs "Shreyas Kumar"
    if (noSpaceName == noSpaceQuery) {
      return ContactMatchResult(
        candidate: candidate,
        tier: MatchTier.whitespaceIndependent,
        score: 800.0,
      );
    }

    final collapsedName = collapseRepeatedChars(normName);
    final singleCharName = collapseAllDuplicates(normName);

    // --- Tier 4: Repeated-Character Match ---
    // Handles "Rakeshhhhhhhh" vs "Rakesh", "Pappa" vs "Papa"
    if (collapsedName == collapsedQuery ||
        singleCharName == singleCharQuery ||
        collapsedName == normalizedQuery ||
        normName == collapsedQuery) {
      return ContactMatchResult(
        candidate: candidate,
        tier: MatchTier.repeatedCharacter,
        score: 700.0,
      );
    }

    // --- Tier 5: Token and Prefix Match ---
    final nameTokens = normName
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final queryTokens = normalizedQuery
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    // Single-word query token matching
    if (queryTokens.length == 1) {
      final token = queryTokens.first;

      // Exact token match (e.g. "Rahul" in "Rahul Kumar")
      if (nameTokens.any((t) => t == token)) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.tokenOrPrefix,
          score: 650.0,
        );
      }

      // Prefix match (e.g. "Rah" starts "Rahul")
      if (nameTokens.any((t) => t.startsWith(token)) ||
          normName.startsWith(token)) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.tokenOrPrefix,
          score: 600.0,
        );
      }

      // Whitespace-independent substring
      if (noSpaceName.contains(token)) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.tokenOrPrefix,
          score: 550.0,
        );
      }
    } else {
      // Multi-word query: all query words must match tokens in contact name
      final allTokensPresent = queryTokens.every(
        (qt) => nameTokens.any((nt) => nt == qt || nt.startsWith(qt)),
      );
      if (allTokensPresent) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.tokenOrPrefix,
          score: 620.0,
        );
      }

      if (normName.startsWith(normalizedQuery)) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.tokenOrPrefix,
          score: 600.0,
        );
      }
    }

    // --- Tier 6: High-Confidence Length-Sensitive Fuzzy Match ---
    // Prevents broad fuzzy matches for very short inputs (< 3 chars)
    if (noSpaceQuery.length >= 3) {
      // 1. Full string distance
      final distance = levenshteinDistance(noSpaceName, noSpaceQuery);
      final maxLen = max(noSpaceName.length, noSpaceQuery.length);
      final similarityScore = 1.0 - (distance / maxLen);

      final bool isLengthAcceptable = noSpaceQuery.length <= 4
          ? distance <= 1 && similarityScore >= 0.70
          : distance <= 2 && similarityScore >= 0.70;

      if (isLengthAcceptable) {
        return ContactMatchResult(
          candidate: candidate,
          tier: MatchTier.fuzzyMatch,
          score: 500.0 * similarityScore,
        );
      }

      // 2. Token-level fuzzy match
      if (queryTokens.length == 1) {
        final qToken = queryTokens.first;
        if (qToken.length >= 3) {
          for (final nToken in nameTokens) {
            final tDist = levenshteinDistance(nToken, qToken);
            final tMax = max(nToken.length, qToken.length);
            final tSim = 1.0 - (tDist / tMax);

            final bool isTokenMatch = qToken.length <= 4
                ? tDist <= 1 && tSim >= 0.75
                : tDist <= 2 && tSim >= 0.75;

            if (isTokenMatch) {
              return ContactMatchResult(
                candidate: candidate,
                tier: MatchTier.fuzzyMatch,
                score: 450.0 * tSim,
              );
            }
          }
        }
      } else {
        // Multi-word query: every query token must match at least one name token (exact or fuzzy >= 0.75)
        final allTokensFuzzyMatch = queryTokens.every((qToken) {
          return nameTokens.any((nToken) {
            if (nToken == qToken || nToken.startsWith(qToken)) return true;
            if (qToken.length >= 3) {
              final tDist = levenshteinDistance(nToken, qToken);
              final tMax = max(nToken.length, qToken.length);
              final tSim = 1.0 - (tDist / tMax);
              return qToken.length <= 4
                  ? tDist <= 1 && tSim >= 0.75
                  : tDist <= 2 && tSim >= 0.75;
            }
            return false;
          });
        });

        if (allTokensFuzzyMatch) {
          return ContactMatchResult(
            candidate: candidate,
            tier: MatchTier.fuzzyMatch,
            score: 450.0 * 0.8,
          );
        }
      }
    }

    return null;
  }

  // --- Normalization Utility Methods ---

  /// Converts to lowercase, strips accents/diacritics, removes punctuation,
  /// and normalizes multiple spaces to single space.
  static String normalizeString(String input) {
    if (input.trim().isEmpty) return '';

    String text = input.trim().toLowerCase();
    text = stripDiacritics(text);

    // Remove common punctuation: . , / # ! $ % ^ & * ; : { } = - _ ' " ` ~ ( ) ? [ ]
    text = text.replaceAll(RegExp(r'''[.,/#!$%^&*;:{}=\-_'"`~()?\[\]]'''), ' ');

    // Collapse multiple spaces
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }

  /// Removes all whitespace from [input].
  static String removeWhitespace(String input) {
    return input.replaceAll(RegExp(r'\s+'), '');
  }

  /// Collapses 3 or more repeated characters down to 1 (e.g. "Rakeshhhhh" -> "rakesh").
  static String collapseRepeatedChars(String input) {
    return input.replaceAllMapped(
      RegExp(r'(\w)\1{2,}', caseSensitive: false),
      (match) => match.group(1)!,
    );
  }

  /// Collapses 2 or more repeated characters down to 1 (e.g. "pappa" -> "papa").
  static String collapseAllDuplicates(String input) {
    return input.replaceAllMapped(
      RegExp(r'(\w)\1+', caseSensitive: false),
      (match) => match.group(1)!,
    );
  }

  /// Removes common Unicode diacritics and accents for robust phonetic comparison.
  static String stripDiacritics(String input) {
    const withDia = 'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖØòóôõöøÙÚÛÜùúûüÝýÿÑñÇç';
    const withoutDia =
        'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOOooooooUUUUuuuuYyyNnCc';

    String result = input;
    for (int i = 0; i < withDia.length; i++) {
      result = result.replaceAll(withDia[i], withoutDia[i]);
    }
    return result;
  }

  /// Calculates Levenshtein edit distance between two strings.
  static int levenshteinDistance(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    final List<int> v0 = List<int>.filled(t.length + 1, 0);
    final List<int> v1 = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i <= t.length; i++) {
      v0[i] = i;
    }

    for (int i = 0; i < s.length; i++) {
      v1[0] = i + 1;

      for (int j = 0; j < t.length; j++) {
        final cost = s[i] == t[j] ? 0 : 1;
        v1[j + 1] = min(v1[j] + 1, min(v0[j + 1] + 1, v0[j] + cost));
      }

      for (int j = 0; j <= t.length; j++) {
        v0[j] = v1[j];
      }
    }

    return v1[t.length];
  }
}
