import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Prominent central microphone control for voice interaction.
///
/// Supports interactive recording states:
/// - Idle: "Start speaking"
/// - Listening: "Listening..." with accessible Stop and Cancel controls.
class VoiceActionButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool isListening;
  final String? statusLabel;
  final VoidCallback? onStop;
  final VoidCallback? onCancel;

  const VoiceActionButton({
    super.key,
    required this.onTap,
    this.isListening = false,
    this.statusLabel,
    this.onStop,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final activeLabel = isListening ? 'Listening...' : 'Start speaking';
    final activeStatus =
        statusLabel ??
        (isListening
            ? 'Say: SMS, Email, or Help'
            : 'Voice commands active. Tap to speak.');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: isListening
              ? 'Listening for speech. Tap to stop recording.'
              : 'Start speaking. Tap to activate microphone voice command.',
          hint: isListening ? 'Stops listening' : 'Opens microphone',
          child: Material(
            color: isListening ? AppTheme.primaryNavy : AppTheme.secondaryTeal,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: isListening ? onStop ?? onTap : onTap,
              child: Container(
                width: 104,
                height: 104,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: isListening
                      ? Border.all(color: AppTheme.secondaryTeal, width: 4)
                      : null,
                ),
                child: Icon(
                  isListening ? Icons.mic : Icons.mic_none,
                  color: AppTheme.onSecondaryTeal,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTheme.spacingMedium),

        // Visible text label
        Text(
          activeLabel,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryText,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppTheme.spacingXSmall),

        // Visible status indicator
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingSmall,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: isListening ? AppTheme.surface : AppTheme.background,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isListening ? AppTheme.secondaryTeal : AppTheme.border,
            ),
          ),
          child: Text(
            activeStatus,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isListening
                  ? AppTheme.secondaryTeal
                  : AppTheme.secondaryText,
            ),
            textAlign: TextAlign.center,
          ),
        ),

        // Stop and Cancel session controls shown while actively listening
        if (isListening) ...[
          const SizedBox(height: AppTheme.spacingMedium),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (onStop != null) ...[
                Semantics(
                  button: true,
                  label: 'Stop listening and process speech',
                  child: ElevatedButton.icon(
                    onPressed: onStop,
                    icon: const Icon(Icons.check, size: 20),
                    label: const Text('Done'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(100, AppTheme.minTouchTargetSize),
                      backgroundColor: AppTheme.primaryNavy,
                      foregroundColor: AppTheme.onPrimaryNavy,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.spacingMedium),
              ],
              if (onCancel != null)
                Semantics(
                  button: true,
                  label: 'Cancel voice command',
                  child: OutlinedButton.icon(
                    onPressed: onCancel,
                    icon: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppTheme.error,
                    ),
                    label: const Text(
                      'Cancel',
                      style: TextStyle(color: AppTheme.error),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(100, AppTheme.minTouchTargetSize),
                      side: const BorderSide(color: AppTheme.error),
                      backgroundColor: AppTheme.surface,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
