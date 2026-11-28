import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/services/tts_service.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/screens/recipient_selection_screen.dart';
import 'package:voicebridge/features/home/widgets/communication_action_card.dart';
import 'package:voicebridge/features/home/widgets/help_dialog.dart';
import 'package:voicebridge/features/home/widgets/home_header.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';
import 'package:voicebridge/features/speech/controllers/voice_interaction_controller.dart';

/// Accessible home screen for VoiceBridge with integrated speech recognition
/// and Text-to-Speech (TTS) voice command interaction.
class HomeScreen extends StatefulWidget {
  final TtsService? ttsService;
  final VoiceInteractionController? voiceController;

  const HomeScreen({super.key, this.ttsService, this.voiceController});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final TtsService _ttsService;
  late final VoiceInteractionController _voiceController;

  static const String _welcomeMessage =
      'Welcome to VoiceBridge, your accessible communication assistant. '
      'Tap Start speaking and say send SMS, send email, or help. '
      'SMS and email recipient selection and message composition are active.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _ttsService = widget.ttsService ?? TtsService.instance;
    _voiceController =
        widget.voiceController ??
        VoiceInteractionController(
          ttsService: _ttsService,
          onOpenHelp: () {
            if (mounted) {
              HelpDialog.show(context);
            }
          },
          onOpenSmsRecipientSelection: () {
            if (mounted) {
              _navigateToRecipientSelection(CommunicationType.sms);
            }
          },
          onOpenEmailRecipientSelection: () {
            if (mounted) {
              _navigateToRecipientSelection(CommunicationType.email);
            }
          },
        );

    // Initialize TTS and speak official welcome announcement after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _ttsService.initialize();
      await _ttsService.speak(_welcomeMessage);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _voiceController.handleAppBackgrounded();
      _ttsService.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voiceController.dispose();
    _ttsService.stop();
    super.dispose();
  }

  void _navigateToRecipientSelection(CommunicationType type) {
    if (_voiceController.isListening) {
      _voiceController.cancelSession();
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecipientSelectionScreen(communicationType: type),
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
            // Navy application header
            const HomeHeader(),

            // Scrollable body respecting bottom navigation insets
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

                      // Replay Welcome Audio Button
                      OutlinedButton(
                        onPressed: () {
                          _voiceController.cancelSession();
                          _ttsService.speak(_welcomeMessage);
                        },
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

                      const SizedBox(height: AppTheme.spacingXLarge),

                      // Central Voice Interaction Area
                      ValueListenableBuilder<VoiceInteractionState>(
                        valueListenable: _voiceController.stateNotifier,
                        builder: (context, interactionState, _) {
                          final isListening =
                              interactionState ==
                              VoiceInteractionState.listening;

                          return VoiceActionButton(
                            isListening: isListening,
                            onTap: () =>
                                _voiceController.startListeningSession(),
                            onStop: () => _voiceController.stopListening(),
                            onCancel: () => _voiceController.cancelSession(),
                          );
                        },
                      ),

                      const SizedBox(height: AppTheme.spacingLarge),

                      // Real-time Speech Transcript Area
                      ValueListenableBuilder<String>(
                        valueListenable: _voiceController.currentTranscript,
                        builder: (context, transcript, _) {
                          return ValueListenableBuilder<String>(
                            valueListenable: _voiceController.statusMessage,
                            builder: (context, statusMsg, _) {
                              return ValueListenableBuilder<bool>(
                                valueListenable:
                                    _voiceController.isFinalTranscript,
                                builder: (context, isFinal, _) {
                                  final hasText = transcript.trim().isNotEmpty;

                                  return Semantics(
                                    liveRegion: true,
                                    label: hasText
                                        ? 'Speech transcript: $transcript. Status: $statusMsg'
                                        : 'Status: $statusMsg',
                                    child: Container(
                                      padding: const EdgeInsets.all(
                                        AppTheme.spacingMedium,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surface,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: hasText
                                              ? AppTheme.secondaryTeal
                                              : AppTheme.border,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                hasText
                                                    ? Icons.record_voice_over
                                                    : Icons.info_outline,
                                                size: 20,
                                                color: hasText
                                                    ? AppTheme.secondaryTeal
                                                    : AppTheme.secondaryText,
                                              ),
                                              const SizedBox(
                                                width: AppTheme.spacingSmall,
                                              ),
                                              Text(
                                                hasText
                                                    ? (isFinal
                                                          ? 'Command Recognized:'
                                                          : 'Hearing...')
                                                    : 'Status:',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                  color: hasText
                                                      ? AppTheme.secondaryTeal
                                                      : AppTheme.secondaryText,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            hasText ? transcript : statusMsg,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: hasText
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              color: hasText
                                                  ? AppTheme.primaryText
                                                  : AppTheme.secondaryText,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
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
                        description: 'Select recipient and dictate SMS message',
                        statusLabel: 'SMS Composition Active',
                        onTap: () => _navigateToRecipientSelection(
                          CommunicationType.sms,
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingMedium),

                      // Email Option Card
                      CommunicationActionCard(
                        icon: Icons.mail_outline,
                        title: 'Send Email',
                        description: 'Select recipient, dictate subject, and compose email',
                        statusLabel: 'Email Composition Active',
                        onTap: () => _navigateToRecipientSelection(
                          CommunicationType.email,
                        ),
                      ),

                      const SizedBox(height: AppTheme.spacingLarge),

                      // Dedicated Accessible Help & Instructions Action
                      Semantics(
                        button: true,
                        label: 'Help and Instructions. View app guide and voice command reference.',
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _voiceController.cancelSession();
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
