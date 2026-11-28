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
              title: 'How to Compose SMS with Voice',
              content:
                  '1. Select Recipient: Say "Send SMS" or tap the SMS card. Search contacts by speaking a name, or enter a number manually.\n'
                  '2. Dictate Message: After confirming the recipient, speak your message naturally.\n'
                  '3. Continue or Edit: Say "Continue dictating" to append more content, or edit directly in the text box.\n'
                  '4. Review & Confirm: Listen to the spoken read-back of recipient and message. Say "Confirm" to open the messaging app.\n'
                  '5. Send: The official Android messaging application opens with recipient and message populated. Use its Send button to complete sending.\n'
                  '6. Cancel: Say "Cancel" at any time to abort safely.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'How to Compose Email with Voice',
              content:
                  '1. Select Recipient: Say "Send email" or tap the Email card. Select a contact or speak an email address.\n'
                  '2. Dictate Subject: When prompted, speak your email subject (or say "skip" for no subject).\n'
                  '3. Dictate Body: Speak your email body naturally.\n'
                  '4. Review or Continue: Say "Continue dictating" to add more text, or edit fields manually.\n'
                  '5. Review & Confirm: Listen to the complete read-back. Say "Confirm" to launch your email app.\n'
                  '6. Send: The official Android email app opens with recipient, subject, and body populated. Use its Send button to complete sending.\n'
                  '7. Cancel: Say "Cancel" at any time to abort safely.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Current Status (Milestone 7)',
              content:
                  '• Voice-guided SMS & Email recipient selection and composition active.\n'
                  '• Real Android contacts search with intelligent matching active.\n'
                  '• Email address normalization, spoken symbol conversion, and nearest suggestions active.\n'
                  '• Subject and body dictation, continuous appending, and manual editing active.\n'
                  '• Explicit final confirmation and Android Email client integration active.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Upcoming Milestones',
              content: '• Milestone 8: Spoken error recovery, accessibility refinement, and offline robustness.',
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
