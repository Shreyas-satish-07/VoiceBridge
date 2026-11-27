import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';

/// Accessible numbered candidate tile for selecting a contact from search results.
class ContactCandidateTile extends StatelessWidget {
  final int index;
  final ContactCandidate candidate;
  final CommunicationType communicationType;
  final VoidCallback onTap;

  const ContactCandidateTile({
    super.key,
    required this.index,
    required this.candidate,
    required this.communicationType,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final destinations = candidate.destinationsFor(communicationType);
    final count = destinations.length;
    final destinationSummary = count == 1
        ? '${destinations.first.label}: ${destinations.first.value}'
        : '$count ${communicationType == CommunicationType.sms ? 'numbers' : 'emails'} available';

    final semanticLabel =
        'Option $index: ${candidate.displayName}. $destinationSummary. Tap to select.';

    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppTheme.minTouchTargetSize,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spacingMedium,
              vertical: AppTheme.spacingSmall + 4,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1.5),
            ),
            child: Row(
              children: [
                // Number badge
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryNavy,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$index',
                    style: const TextStyle(
                      color: AppTheme.onPrimaryNavy,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.spacingMedium),

                // Name and destination preview
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        candidate.displayName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        destinationSummary,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: AppTheme.spacingSmall),
                const Icon(
                  Icons.arrow_forward_ios,
                  size: 18,
                  color: AppTheme.secondaryTeal,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
