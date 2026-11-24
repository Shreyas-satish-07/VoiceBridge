import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Accessible Help and Instructions dialog accurately communicating
/// the purpose, intended workflow, and incremental development status of VoiceBridge.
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
              title: 'Intended Voice Workflow',
              content:
                  '1. Tap or voice-trigger the assistant.\n'
                  '2. Speak the communication mode (SMS or Email).\n'
                  '3. Dictate the recipient and message.\n'
                  '4. Listen to spoken read-back for verification.\n'
                  '5. Give explicit voice confirmation to open the native Android composer.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Current Status (Milestone 3)',
              content:
                  '• Text-to-Speech (TTS) integration active.\n'
                  '• Spoken audio welcome announcement on launch.\n'
                  '• Spoken audio feedback on interactive actions.\n'
                  '• Accessible Replay Welcome and Stop Audio controls.\n'
                  '• High-contrast visual layout and TalkBack semantic structure.\n'
                  '• Note: Speech recognition, SMS, and Email services are not yet active in this milestone.',
            ),
            const SizedBox(height: AppTheme.spacingMedium),
            _buildSection(
              title: 'Upcoming Milestones',
              content:
                  '• Milestone 4: Voice command recognition & Speech-to-Text.\n'
                  '• Milestone 5: Voice message composition, read-back & confirmation.\n'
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
