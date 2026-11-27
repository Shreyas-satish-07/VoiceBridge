import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Accessible Help and Instructions dialog accurately communicating
/// the purpose, supported voice commands, and incremental development status of VoiceBridge.
class HelpDialog extends StatelessWidget {
  const HelpDialog({super.key});

  /// Helper to display the dialog accessibly
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => const HelpDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Semantics(
        header: true,
        label: 'Help and Instructions',
        child: const Row(
          children: [
            Icon(Icons.help_outline, color: AppTheme.primaryNavy, size: 26),
            SizedBox(width: AppTheme.spacingSmall),
            Expanded(
              child: Text(
                'Help & Instructions',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryText,
                ),
              ),
            ),
          ],
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSection(
              title: 'Purpose of VoiceBridge',
              content: 'VoiceBridge is an assistive mobile application designed to enable visually impaired users to independently compose and send SMS messages and emails using voice interaction (supporting SDG 10: Reduced Inequalities).',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'How to Use Voice Commands',
              content:
                  '1. Tap the central "Start speaking" button to open the microphone.\n'
                  '2. Speak one of the supported commands clearly.\n'
                  '3. Tap "Done" to finish or "Cancel" to abort.\n'
                  '4. Listen to the spoken confirmation from VoiceBridge.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Supported Voice Commands',
              content:
                  '• SMS: "Send SMS", "Send an SMS", "Send a text", "Send a text message", "Compose a message"\n'
                  '• Email: "Send email", "Send an email", "Compose an email"\n'
                  '• Help: "Help", "Instructions", "Help me"\n'
                  '• Repeat: "Repeat instructions", "Read instructions", "Repeat help"\n'
                  '• Cancel: "Cancel", "Stop", "Never mind"',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Current Status (Milestone 5)',
              content:
                  '• Recipient selection active for SMS and Email.\n'
                  '• Real Android contacts search with local deterministic matching active.\n'
                  '• Numbered voice candidate choices and destination picker active.\n'
                  '• Accessible manual recipient entry fallback active.\n'
                  '• Spoken read-back and explicit confirmation active.\n'
                  '• Note: Message composition (subject and body dictation) is scheduled for upcoming milestones.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Upcoming Milestones',
              content:
                  '• Milestone 6: Android SMS composer integration.\n'
                  '• Milestone 7: Android Email client integration.\n'
                  '• Milestone 8: Spoken error recovery & offline robustness.',
            ),
          ],
        ),
      ),
      actions: [
        Semantics(
          button: true,
          label: 'Close help dialog',
          child: ElevatedButton(
            onPressed: () {
              TtsService.instance.stop();
              Navigator.of(context).pop();
            },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                AppTheme.minTouchTargetSize,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.onPrimaryNavy,
            ),
            child: const Text('Close'),
          ),
        ),
      ],
    );
  }

  Widget _buildSection({required String title, required String content}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryText,
          ),
        ),
        const SizedBox(height: AppTheme.spacingXSmall),
        Text(
          content,
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: AppTheme.secondaryText,
          ),
        ),
      ],
    );
  }
}
