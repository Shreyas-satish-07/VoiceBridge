import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Prominent central microphone control for voice interaction.
///
/// For Milestone 2, this control is clearly marked as unavailable to maintain
/// strict functional honesty without simulating speech recognition or listening.
class VoiceActionButton extends StatelessWidget {
  final VoidCallback onTap;

  const VoiceActionButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Start speaking. Voice interaction is unavailable in this milestone.',
          hint: 'Tap for details on voice availability',
          child: Material(
            color: AppTheme.secondaryTeal,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Container(
                width: 104,
                height: 104,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle),
                child: const Icon(
                  Icons.mic,
                  color: AppTheme.onSecondaryTeal,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTheme.spacingMedium),
        // Visible text label
        const Text(
          'Start speaking',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryText,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppTheme.spacingXSmall),
        // Visible status indicator communicating functional honesty
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingSmall,
            vertical: 2,
          ),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppTheme.border),
          ),
          child: const Text(
            'Voice interaction unavailable in this milestone',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.secondaryText,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
