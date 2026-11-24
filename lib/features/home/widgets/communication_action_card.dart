import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Reusable accessible action card for communication options (SMS, Email).
///
/// Designed with high contrast, large touch targets, clear labels,
/// and honest status indications for unavailable milestone features.
class CommunicationActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String statusLabel;
  final VoidCallback onTap;

  const CommunicationActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.statusLabel = 'Unavailable in Milestone 2',
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $description. Status: $statusLabel.',
      hint: 'Tap for details on feature availability',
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
            padding: const EdgeInsets.all(AppTheme.spacingMedium),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1.5),
            ),
            child: Row(
              children: [
                // Action Icon Container
                Semantics(
                  excludeSemantics: true,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Icon(icon, color: AppTheme.primaryNavy, size: 26),
                  ),
                ),
                const SizedBox(width: AppTheme.spacingMedium),

                // Title, description and status badge
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTheme.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Status badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Text(
                          statusLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: AppTheme.spacingSmall),
                // Forward chevron
                Semantics(
                  excludeSemantics: true,
                  child: const Icon(
                    Icons.chevron_right,
                    color: AppTheme.secondaryText,
                    size: 24,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
