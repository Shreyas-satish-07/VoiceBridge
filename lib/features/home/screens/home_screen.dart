import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/home/widgets/communication_action_card.dart';
import 'package:voicebridge/features/home/widgets/help_dialog.dart';
import 'package:voicebridge/features/home/widgets/home_header.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';

/// Accessible home screen for VoiceBridge with integrated Text-to-Speech (TTS).
///
/// Implements Milestone 3 capabilities:
/// - Automatic spoken audio welcome announcement on app launch.
/// - Accessible Replay Welcome Audio and Stop Speaking controls with text-wrapping resilience.
/// - Spoken feedback accompanying all button interactions and dialogs.
/// - Preserves Milestone 2 high-contrast visual identity and accessibility semantics.
class HomeScreen extends StatefulWidget {
  final TtsService? ttsService;

  const HomeScreen({super.key, this.ttsService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TtsService _ttsService;

  @override
  void initState() {
    super.initState();
    _ttsService = widget.ttsService ?? TtsService.instance;

    // Initialize TTS and announce audio welcome message once UI is ready
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _ttsService.initialize();
      await _ttsService.speakWelcomeMessage();
    });
  }

  @override
  void dispose() {
    _ttsService.stop();
    super.dispose();
  }

  void _showFeatureStatusDialog(
    BuildContext context, {
    required String title,
    required String message,
    required String spokenFeedback,
  }) {
    // Provide spoken feedback for visually impaired users
    _ttsService.speak(spokenFeedback);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryText,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(
            fontSize: 16,
            color: AppTheme.secondaryText,
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              _ttsService.stop();
              Navigator.of(dialogContext).pop();
            },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                AppTheme.minTouchTargetSize,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.onPrimaryNavy,
            ),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppTheme.background,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppTheme.background,
        body: Column(
          children: [
            // Navy application header (respects top status bar insets)
            const HomeHeader(),

            // Scrollable body respecting bottom navigation insets and supporting vertical scroll
            Expanded(
              child: SafeArea(
                top: false,
                bottom: true,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spacingMedium,
                    vertical: AppTheme.spacingLarge,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Welcome Section
                      Semantics(
                        header: true,
                        label: 'Welcome section: How can we help? Communicate using your voice.',
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'How can we help?',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryText,
                              ),
                            ),
                            SizedBox(height: AppTheme.spacingXSmall),
                            Text(
                              'Communicate using your voice.',
                              style: TextStyle(
                                fontSize: 16,
                                color: AppTheme.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingMedium),

                      // Accessible Audio Control (Replay & Stop Speech)
                      ValueListenableBuilder<TtsState>(
                        valueListenable: _ttsService.stateNotifier,
                        builder: (context, ttsState, _) {
                          final isSpeaking = ttsState == TtsState.playing;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Replay Audio Welcome Button (Wraps cleanly at all font scales)
                              Semantics(
                                button: true,
                                label: 'Replay audio welcome message',
                                hint: 'Plays spoken welcome and instructions',
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _ttsService.speakWelcomeMessage(),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(
                                      double.infinity,
                                      AppTheme.minTouchTargetSize,
                                    ),
                                    side: const BorderSide(
                                      color: AppTheme.border,
                                      width: 1.5,
                                    ),
                                    backgroundColor: AppTheme.surface,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppTheme.spacingMedium,
                                      vertical: AppTheme.spacingSmall,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.volume_up,
                                        color: AppTheme.primaryNavy,
                                        size: 22,
                                      ),
                                      SizedBox(width: AppTheme.spacingSmall),
                                      Flexible(
                                        child: Text(
                                          'Replay Welcome Audio',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.primaryNavy,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              if (isSpeaking) ...[
                                const SizedBox(height: AppTheme.spacingSmall),
                                // Stop Speech Button (appears when speaking)
                                Semantics(
                                  button: true,
                                  label: 'Stop spoken audio',
                                  hint: 'Interrupts current speech output',
                                  child: ElevatedButton(
                                    onPressed: () => _ttsService.stop(),
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(
                                        double.infinity,
                                        AppTheme.minTouchTargetSize,
                                      ),
                                      backgroundColor: AppTheme.error,
                                      foregroundColor: AppTheme.onError,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppTheme.spacingMedium,
                                        vertical: AppTheme.spacingSmall,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.stop,
                                          color: AppTheme.onError,
                                          size: 22,
                                        ),
                                        SizedBox(width: AppTheme.spacingSmall),
                                        Flexible(
                                          child: Text(
                                            'Stop Audio',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.onError,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: AppTheme.spacingXLarge),

                      // Central Voice Interaction Area
                      Center(
                        child: VoiceActionButton(
                          onTap: () {
                            _showFeatureStatusDialog(
                              context,
                              title: 'Voice Interaction Status',
                              message:
                                  'Speech recognition and voice commands are not active in Milestone 3.\n\n'
                                  'Voice command recognition and Speech-to-Text services will be integrated in Milestone 4.',
                              spokenFeedback: 'Voice interaction is unavailable in this milestone. Speech recognition will be integrated in Milestone 4.',
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingXLarge),

                      // Communication Options Header
                      Semantics(
                        header: true,
                        label: 'Communication options section',
                        child: const Text(
                          'Communication Options',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryText,
                          ),
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingMedium),

                      // SMS Option Card
                      CommunicationActionCard(
                        icon: Icons.chat_bubble_outline,
                        title: 'Send SMS',
                        description: 'Compose a text message',
                        statusLabel: 'Unavailable in Milestone 3',
                        onTap: () {
                          _showFeatureStatusDialog(
                            context,
                            title: 'SMS Feature Status',
                            message:
                                'SMS composition and recipient selection are not active in Milestone 3.\n\n'
                                'The voice-guided SMS workflow and Android SMS composer integration will be implemented in upcoming milestones.',
                            spokenFeedback: 'Send SMS. Compose a text message. This feature will be integrated in upcoming milestones.',
                          );
                        },
                      ),

                      const SizedBox(height: AppTheme.spacingMedium),

                      // Email Option Card
                      CommunicationActionCard(
                        icon: Icons.mail_outline,
                        title: 'Send Email',
                        description: 'Compose an email',
                        statusLabel: 'Unavailable in Milestone 3',
                        onTap: () {
                          _showFeatureStatusDialog(
                            context,
                            title: 'Email Feature Status',
                            message:
                                'Email composition and recipient selection are not active in Milestone 3.\n\n'
                                'The voice-guided Email workflow and Android email intent integration will be implemented in upcoming milestones.',
                            spokenFeedback: 'Send Email. Compose an email. This feature will be integrated in upcoming milestones.',
                          );
                        },
                      ),

                      const SizedBox(height: AppTheme.spacingLarge),

                      // Dedicated Accessible Help & Instructions Action
                      Semantics(
                        button: true,
                        label: 'Help and Instructions. View app guide and development status.',
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _ttsService.speak(
                              'Opening Help and Instructions dialog.',
                            );
                            HelpDialog.show(context);
                          },
                          icon: const Icon(
                            Icons.help_outline,
                            color: AppTheme.primaryNavy,
                            size: 22,
                          ),
                          label: const Text(
                            'Help & Instructions',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(
                              double.infinity,
                              AppTheme.minTouchTargetSize,
                            ),
                            side: const BorderSide(
                              color: AppTheme.border,
                              width: 1.5,
                            ),
                            backgroundColor: AppTheme.surface,
                            padding: const EdgeInsets.symmetric(
                              vertical: AppTheme.spacingMedium,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingMedium),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
