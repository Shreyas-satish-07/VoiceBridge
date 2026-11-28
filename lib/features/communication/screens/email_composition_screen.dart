import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/communication/controllers/email_composition_controller.dart';
import 'package:voicebridge/features/communication/models/email_draft.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/screens/recipient_selection_screen.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';

/// Accessible Material 3 Screen for voice-based and manual Email composition.
///
/// Features confirmed recipient review, speech recognition for subject & body,
/// live transcript feedback, manual correction fields, draft read-back, and
/// real Android Email client dispatch via RFC-compliant mailto intents.
class EmailCompositionScreen extends StatefulWidget {
  final ConfirmedRecipient recipient;
  final EmailCompositionController? controller;

  const EmailCompositionScreen({
    super.key,
    required this.recipient,
    this.controller,
  });

  @override
  State<EmailCompositionScreen> createState() => _EmailCompositionScreenState();
}

class _EmailCompositionScreenState extends State<EmailCompositionScreen> {
  late final EmailCompositionController _controller;
  late final TextEditingController _subjectController;
  late final TextEditingController _bodyController;
  bool _isInternalController = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _isInternalController = true;
      _controller = EmailCompositionController(
        initialRecipient: widget.recipient,
        onChangeRecipient: _handleChangeRecipient,
      );
    }

    _subjectController = TextEditingController(
      text: _controller.currentDraft.subject,
    );
    _bodyController = TextEditingController(
      text: _controller.currentDraft.body,
    );

    // Sync draft updates with text editing controllers without resetting cursor
    _controller.draftNotifier.addListener(_syncDraftToTextFields);

    // Automatically prompt and start voice composition after first build frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller.startComposition();
      }
    });
  }

  void _syncDraftToTextFields() {
    final draft = _controller.currentDraft;
    if (_subjectController.text != draft.subject) {
      _subjectController.value = TextEditingValue(
        text: draft.subject,
        selection: TextSelection.collapsed(offset: draft.subject.length),
      );
    }
    if (_bodyController.text != draft.body) {
      _bodyController.value = TextEditingValue(
        text: draft.body,
        selection: TextSelection.collapsed(offset: draft.body.length),
      );
    }
  }

  Future<void> _handleChangeRecipient() async {
    final nav = Navigator.of(context);
    final ConfirmedRecipient? newRecipient = await nav.push<ConfirmedRecipient>(
      MaterialPageRoute(
        builder: (_) => const RecipientSelectionScreen(
          communicationType: CommunicationType.email,
          isChangeRecipient: true,
        ),
      ),
    );

    if (newRecipient != null && mounted) {
      _controller.updateRecipient(newRecipient);
    }
  }

  Future<bool> _handleWillPop() async {
    if (!_controller.hasNonEmptyDraft) {
      return true;
    }

    final bool? discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Email Draft?'),
        content: const Text(
          'You have unsent email content. Are you sure you want to discard your draft and return?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    return discard ?? false;
  }

  @override
  void dispose() {
    _controller.draftNotifier.removeListener(_syncDraftToTextFields);
    _subjectController.dispose();
    _bodyController.dispose();
    if (_isInternalController) {
      _controller.dispose();
    } else {
      _controller.handleAppBackgrounded();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        final shouldPop = await _handleWillPop();
        if (shouldPop && mounted) {
          nav.pop();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            backgroundColor: AppTheme.primaryNavy,
            foregroundColor: AppTheme.onPrimaryNavy,
            elevation: 2,
            title: const Text(
              'Compose Email',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            actions: [
              Semantics(
                button: true,
                label: 'Read email aloud',
                child: IconButton(
                  icon: const Icon(Icons.volume_up, size: 26),
                  tooltip: 'Read email aloud',
                  onPressed: () => _controller.readEmailAloud(),
                ),
              ),
              Semantics(
                button: true,
                label: 'Clear draft',
                child: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 24),
                  tooltip: 'Clear draft',
                  onPressed: _showClearDraftDialog,
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spacingMedium,
                vertical: AppTheme.spacingMedium,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Confirmed Recipient Header Card
                  _buildRecipientCard(),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 2. Status Banner (Live Region)
                  _buildStatusBanner(),

                  const SizedBox(height: AppTheme.spacingLarge),

                  // 3. Central Voice Action Button & Microphone
                  _buildVoiceInteractionSection(),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 4. Live Speech Transcript Display
                  _buildTranscriptSection(),

                  const SizedBox(height: AppTheme.spacingLarge),

                  // 5. Subject Section
                  _buildSubjectSection(),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 6. Body Section
                  _buildBodySection(),

                  const SizedBox(height: AppTheme.spacingXLarge),

                  // 7. Accessible Action Buttons
                  _buildActionButtons(),

                  const SizedBox(height: AppTheme.spacingLarge),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Confirmed Recipient Card with "Change Recipient" button.
  Widget _buildRecipientCard() {
    return ValueListenableBuilder<EmailDraft>(
      valueListenable: _controller.draftNotifier,
      builder: (context, draft, _) {
        final recipient = draft.recipient;
        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.primaryNavy, width: 1.5),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: AppTheme.primaryNavy,
                radius: 22,
                child: Icon(Icons.mail_outline, color: Colors.white, size: 22),
              ),
              const SizedBox(width: AppTheme.spacingMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (recipient.displayName != null &&
                        recipient.displayName!.isNotEmpty) ...[
                      Text(
                        recipient.displayName!,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      recipient.destination,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppTheme.secondaryTeal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'Change recipient',
                child: OutlinedButton(
                  onPressed: _handleChangeRecipient,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(64, AppTheme.minTouchTargetSize),
                    foregroundColor: AppTheme.primaryNavy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spacingSmall,
                    ),
                  ),
                  child: const Text('Change'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Status & Accessibility Live Region Banner.
  Widget _buildStatusBanner() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.statusMessageNotifier,
      builder: (context, statusMsg, _) {
        return ValueListenableBuilder<String?>(
          valueListenable: _controller.errorMessageNotifier,
          builder: (context, errorMsg, _) {
            final hasError = errorMsg != null && errorMsg.isNotEmpty;
            final displayText = hasError ? errorMsg : statusMsg;

            if (displayText.isEmpty) return const SizedBox.shrink();

            return Semantics(
              liveRegion: true,
              label: hasError ? 'Error: $displayText' : 'Status: $displayText',
              child: Container(
                padding: const EdgeInsets.all(AppTheme.spacingMedium),
                decoration: BoxDecoration(
                  color: hasError
                      ? AppTheme.error.withValues(alpha: 0.1)
                      : AppTheme.secondaryTeal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: hasError ? AppTheme.error : AppTheme.secondaryTeal,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      hasError ? Icons.error_outline : Icons.info_outline,
                      color: hasError ? AppTheme.error : AppTheme.secondaryTeal,
                      size: 24,
                    ),
                    const SizedBox(width: AppTheme.spacingSmall),
                    Expanded(
                      child: Text(
                        displayText,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: hasError
                              ? AppTheme.error
                              : AppTheme.primaryNavy,
                          height: 1.3,
                        ),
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
  }

  /// Voice Action Button centered with accessibility semantics.
  Widget _buildVoiceInteractionSection() {
    return ValueListenableBuilder<bool>(
      valueListenable: _controller.isListeningNotifier,
      builder: (context, isListening, _) {
        return Center(
          child: VoiceActionButton(
            isListening: isListening,
            onTap: () {
              // Tapping starts sequential composition or continues dictating
              if (!_controller.currentDraft.hasSubject) {
                _controller.dictateSubject();
              } else if (!_controller.currentDraft.hasBody) {
                _controller.dictateBody();
              } else {
                _controller.continueDictatingBody();
              }
            },
            onStop: () => _controller.enterReviewState(),
            onCancel: () => _controller.cancelWorkflow(),
          ),
        );
      },
    );
  }

  /// Live transcript display during active speech recognition.
  Widget _buildTranscriptSection() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.currentTranscript,
      builder: (context, transcript, _) {
        if (transcript.isEmpty) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.secondaryTeal, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.record_voice_over,
                    size: 18,
                    color: AppTheme.secondaryTeal,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Hearing speech...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondaryTeal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                transcript,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryText,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Subject Line Input Section.
  Widget _buildSubjectSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            const Text(
              'Subject:',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryText,
              ),
            ),
            Semantics(
              button: true,
              label: 'Dictate subject',
              child: TextButton.icon(
                onPressed: () => _controller.dictateSubject(),
                icon: const Icon(Icons.mic, size: 18),
                label: const Text('Dictate Subject'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.secondaryTeal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Semantics(
          label: 'Email subject input field',
          child: TextField(
            controller: _subjectController,
            onChanged: (text) => _controller.updateSubjectManually(text),
            decoration: InputDecoration(
              hintText: 'Enter or speak email subject...',
              fillColor: AppTheme.surface,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.border),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spacingMedium,
                vertical: AppTheme.spacingSmall + 4,
              ),
            ),
            style: const TextStyle(
              fontSize: 16,
              color: AppTheme.primaryText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// Message Body Input Section with Character Counter using Wrap.
  Widget _buildBodySection() {
    return ValueListenableBuilder<EmailDraft>(
      valueListenable: _controller.draftNotifier,
      builder: (context, draft, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  'Message Body:',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryText,
                  ),
                ),
                Text(
                  '${draft.bodyLength} characters',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.secondaryText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: 'Email body input field',
              child: TextField(
                controller: _bodyController,
                maxLines: 6,
                minLines: 4,
                onChanged: (text) => _controller.updateBodyManually(text),
                decoration: InputDecoration(
                  hintText: 'Dictate or type your email message...',
                  fillColor: AppTheme.surface,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.border),
                  ),
                  contentPadding: const EdgeInsets.all(AppTheme.spacingMedium),
                ),
                style: const TextStyle(
                  fontSize: 16,
                  color: AppTheme.primaryText,
                  height: 1.4,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Accessible Action Buttons.
  Widget _buildActionButtons() {
    return ValueListenableBuilder<EmailCompositionState>(
      valueListenable: _controller.stateNotifier,
      builder: (context, state, _) {
        if (state == EmailCompositionState.composerOpened) {
          return _buildComposerOpenedBanner();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Primary Action: Open Email Composer
            Semantics(
              button: true,
              label: 'Open Android email application',
              child: ElevatedButton.icon(
                onPressed: () => _controller.openEmailComposer(),
                icon: const Icon(Icons.send, size: 22),
                label: const Text(
                  'Open Email App',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize + 6,
                  ),
                  backgroundColor: AppTheme.secondaryTeal,
                  foregroundColor: AppTheme.onSecondaryTeal,
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppTheme.spacingMedium),

            // Secondary Action: Continue Dictating Body
            Semantics(
              button: true,
              label: 'Continue dictating email body',
              child: OutlinedButton.icon(
                onPressed: () => _controller.continueDictatingBody(),
                icon: const Icon(Icons.add_comment_outlined, size: 20),
                label: const Text(
                  'Continue Dictating Body',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize,
                  ),
                  foregroundColor: AppTheme.primaryNavy,
                  side: const BorderSide(
                    color: AppTheme.primaryNavy,
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppTheme.spacingSmall),

            // Tertiary Action: Final Review & Verify
            Semantics(
              button: true,
              label: 'Review and verify complete email',
              child: ElevatedButton.icon(
                onPressed: () => _controller.initiateFinalReview(),
                icon: const Icon(Icons.verified_outlined, size: 20),
                label: const Text(
                  'Review & Verify',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize,
                  ),
                  backgroundColor: AppTheme.primaryNavy,
                  foregroundColor: AppTheme.onPrimaryNavy,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppTheme.spacingSmall),

            // Read Email Aloud Button
            Semantics(
              button: true,
              label: 'Read complete email aloud',
              child: OutlinedButton.icon(
                onPressed: () => _controller.readEmailAloud(),
                icon: const Icon(Icons.volume_up, size: 20),
                label: const Text(
                  'Read Email Aloud',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize,
                  ),
                  foregroundColor: AppTheme.secondaryTeal,
                  side: const BorderSide(color: AppTheme.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppTheme.spacingSmall),

            // Cancel Button
            TextButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                final shouldPop = await _handleWillPop();
                if (shouldPop && mounted) {
                  nav.pop();
                }
              },
              child: const Text(
                'Cancel Email',
                style: TextStyle(
                  fontSize: 15,
                  color: AppTheme.secondaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Banner presented after successfully opening the external email app.
  Widget _buildComposerOpenedBanner() {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLarge),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.secondaryTeal, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.mark_email_read_outlined,
            size: 48,
            color: AppTheme.secondaryTeal,
          ),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Email Application Opened',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Review the email and use its Send button to complete sending.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppTheme.spacingLarge),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.onPrimaryNavy,
            ),
            child: const Text('Return to Home'),
          ),
        ],
      ),
    );
  }

  void _showClearDraftDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Email Draft?'),
        content: const Text(
          'This will clear the subject and message body. Are you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              _controller.clearDraft();
              Navigator.of(ctx).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}
