import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/communication/controllers/sms_composition_controller.dart';
import 'package:voicebridge/features/communication/models/sms_draft.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/screens/recipient_selection_screen.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';

/// Screen providing accessible voice-guided and manual SMS message composition,
/// editing, review, and Android system composer dispatch.
class SmsCompositionScreen extends StatefulWidget {
  final ConfirmedRecipient recipient;
  final SmsCompositionController? controller;
  final String? initialMessage;

  const SmsCompositionScreen({
    super.key,
    required this.recipient,
    this.controller,
    this.initialMessage,
  });

  @override
  State<SmsCompositionScreen> createState() => _SmsCompositionScreenState();
}

class _SmsCompositionScreenState extends State<SmsCompositionScreen>
    with WidgetsBindingObserver {
  late final SmsCompositionController _controller;
  late final TextEditingController _textEditingController;
  bool _isInternalTextUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller =
        widget.controller ??
        SmsCompositionController(
          initialRecipient: widget.recipient,
          initialMessage: widget.initialMessage ?? '',
          onChangeRecipient: _handleChangeRecipient,
        );

    _textEditingController = TextEditingController(
      text: _controller.currentDraft.message,
    );

    // Sync controller changes into text editing field
    _controller.draftNotifier.addListener(_onDraftChanged);

    // Sync user typing into controller
    _textEditingController.addListener(_onTextChanged);

    // Auto-prompt and activate dictation after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.startComposition();
    });
  }

  void _onDraftChanged() {
    final currentText = _controller.currentDraft.message;
    if (_textEditingController.text != currentText) {
      _isInternalTextUpdate = true;
      _textEditingController.value = TextEditingValue(
        text: currentText,
        selection: TextSelection.collapsed(offset: currentText.length),
      );
      _isInternalTextUpdate = false;
    }
  }

  void _onTextChanged() {
    if (_isInternalTextUpdate) return;
    final text = _textEditingController.text;
    if (text != _controller.currentDraft.message) {
      _controller.updateMessageManually(text);
    }
  }

  Future<void> _handleChangeRecipient() async {
    _controller.stopListening();

    final result = await Navigator.of(context).push<ConfirmedRecipient>(
      MaterialPageRoute(
        builder: (_) => const RecipientSelectionScreen(
          communicationType: CommunicationType.sms,
        ),
      ),
    );

    if (result != null && mounted) {
      _controller.updateRecipient(result);
    }
  }

  Future<bool> _handleWillPop() async {
    if (!_controller.hasNonEmptyDraft ||
        _controller.currentState == SmsCompositionState.composerOpened) {
      _controller.cancelWorkflow();
      return true;
    }

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard SMS Draft?'),
        content: const Text(
          'You have drafted a message. Are you sure you want to discard it and leave?',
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
            child: const Text('Discard & Leave'),
          ),
        ],
      ),
    );

    if (discard == true) {
      _controller.cancelWorkflow();
      return true;
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _controller.handleAppBackgrounded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.draftNotifier.removeListener(_onDraftChanged);
    _textEditingController.removeListener(_onTextChanged);
    _textEditingController.dispose();
    if (widget.controller == null) {
      _controller.dispose();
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
          systemNavigationBarColor: AppTheme.background,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            title: const Text('Compose SMS'),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Cancel and return',
              onPressed: () async {
                final nav = Navigator.of(context);
                final shouldPop = await _handleWillPop();
                if (shouldPop && mounted) {
                  nav.pop();
                }
              },
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spacingMedium,
                vertical: AppTheme.spacingMedium,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Confirmed Recipient Card
                  _buildRecipientCard(),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 2. Spoken Instruction / Status Banner
                  _buildStatusBanner(),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 3. Central Voice Action Microphone Button
                  ValueListenableBuilder<bool>(
                    valueListenable: _controller.isListeningNotifier,
                    builder: (context, isListening, _) {
                      return VoiceActionButton(
                        isListening: isListening,
                        onTap: () => _controller.startManualListening(),
                        onStop: () => _controller.stopListening(),
                        onCancel: () => _controller.cancelWorkflow(),
                      );
                    },
                  ),

                  const SizedBox(height: AppTheme.spacingMedium),

                  // 4. Real-time Speech Transcript Area
                  _buildTranscriptArea(),

                  const SizedBox(height: AppTheme.spacingLarge),

                  // 5. Editable Message Content Box
                  _buildMessageInputField(),

                  const SizedBox(height: AppTheme.spacingLarge),

                  // 6. Dynamic Context Action Buttons
                  ValueListenableBuilder<SmsCompositionState>(
                    valueListenable: _controller.stateNotifier,
                    builder: (context, state, _) {
                      return _buildActionButtons(state);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the confirmed recipient card with "Change Recipient" option.
  Widget _buildRecipientCard() {
    return ValueListenableBuilder<SmsDraft>(
      valueListenable: _controller.draftNotifier,
      builder: (context, draft, _) {
        final rec = draft.recipient;

        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border, width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.person_pin,
                color: AppTheme.secondaryTeal,
                size: 32,
              ),
              const SizedBox(width: AppTheme.spacingSmall),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (rec.displayName != null &&
                        rec.displayName!.trim().isNotEmpty)
                      Text(
                        rec.displayName!.trim(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryText,
                        ),
                      ),
                    Text(
                      rec.destination,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.secondaryTeal,
                      ),
                    ),
                    if (rec.label != null && rec.label!.isNotEmpty)
                      Text(
                        rec.label!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryText,
                        ),
                      ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'Change SMS recipient',
                child: TextButton.icon(
                  onPressed: _handleChangeRecipient,
                  icon: const Icon(Icons.edit, size: 18),
                  label: const Text('Change'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primaryNavy,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// High-contrast status banner displaying live instructions.
  Widget _buildStatusBanner() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.statusMessageNotifier,
      builder: (context, statusMsg, _) {
        final text = statusMsg.isNotEmpty
            ? statusMsg
            : 'Dictate your message or tap the microphone to begin.';

        return Semantics(
          liveRegion: true,
          label: 'Current status: $text',
          child: Container(
            padding: const EdgeInsets.all(AppTheme.spacingMedium),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.secondaryTeal, width: 1.5),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppTheme.secondaryTeal,
                  size: 24,
                ),
                const SizedBox(width: AppTheme.spacingSmall),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryText,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Real-time live speech transcript display.
  Widget _buildTranscriptArea() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.currentTranscript,
      builder: (context, transcript, _) {
        if (transcript.trim().isEmpty) return const SizedBox.shrink();

        return Semantics(
          liveRegion: true,
          label: 'Hearing: $transcript',
          child: Container(
            padding: const EdgeInsets.all(AppTheme.spacingMedium),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.secondaryTeal, width: 2),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.record_voice_over,
                  color: AppTheme.secondaryTeal,
                  size: 22,
                ),
                const SizedBox(width: AppTheme.spacingSmall),
                Expanded(
                  child: Text(
                    transcript,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Editable multiline text input field with character count.
  Widget _buildMessageInputField() {
    return ValueListenableBuilder<SmsDraft>(
      valueListenable: _controller.draftNotifier,
      builder: (context, draft, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Message Content:',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryText,
                  ),
                ),
                Text(
                  '${draft.characterCount} characters',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.secondaryText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spacingSmall),
            TextField(
              controller: _textEditingController,
              minLines: 3,
              maxLines: 7,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Speak or type your SMS message here...',
                border: OutlineInputBorder(),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: AppTheme.secondaryTeal,
                    width: 2,
                  ),
                ),
              ),
              style: const TextStyle(fontSize: 16, height: 1.4),
            ),
          ],
        );
      },
    );
  }

  /// Workflow action buttons depending on active state.
  Widget _buildActionButtons(SmsCompositionState state) {
    if (state == SmsCompositionState.composerOpened) {
      return _buildComposerOpenedBanner();
    }

    final hasContent = _controller.hasNonEmptyDraft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Primary Action: Open SMS Composer or Review & Confirm
        Semantics(
          button: true,
          label: 'Confirm and open real Android SMS composer',
          child: ElevatedButton.icon(
            onPressed: hasContent
                ? () => _controller.openSmsComposer()
                : () => _controller.startComposition(),
            icon: const Icon(Icons.send, size: 22),
            label: Text(
              hasContent ? 'Open SMS Composer' : 'Dictate Message',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.secondaryTeal,
              foregroundColor: AppTheme.onSecondaryTeal,
              padding: const EdgeInsets.symmetric(
                vertical: AppTheme.spacingSmall + 6,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),

        const SizedBox(height: AppTheme.spacingSmall),

        // 2. Continue Dictating / Add to Message
        if (hasContent) ...[
          OutlinedButton.icon(
            onPressed: () => _controller.continueDictating(),
            icon: const Icon(Icons.add_comment, size: 20),
            label: const Text(
              'Continue Dictating',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              foregroundColor: AppTheme.primaryNavy,
              side: const BorderSide(color: AppTheme.border, width: 1.5),
              padding: const EdgeInsets.symmetric(
                vertical: AppTheme.spacingSmall + 6,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingSmall),

          // 3. Read Message Aloud
          OutlinedButton.icon(
            onPressed: () => _controller.readMessageAloud(),
            icon: const Icon(Icons.volume_up, size: 22),
            label: const Text(
              'Read Message Aloud',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              foregroundColor: AppTheme.primaryNavy,
              side: const BorderSide(color: AppTheme.border, width: 1.5),
              padding: const EdgeInsets.symmetric(
                vertical: AppTheme.spacingSmall + 6,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingSmall),

          // 4. Final Review Prompt
          OutlinedButton.icon(
            onPressed: () => _controller.initiateFinalReview(),
            icon: const Icon(Icons.checklist, size: 22),
            label: const Text(
              'Review & Verify',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              foregroundColor: AppTheme.primaryNavy,
              side: const BorderSide(color: AppTheme.border, width: 1.5),
              padding: const EdgeInsets.symmetric(
                vertical: AppTheme.spacingSmall + 6,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacingSmall),

          // 5. Clear Draft
          TextButton.icon(
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear Message?'),
                  content: const Text(
                    'Are you sure you want to clear your current message draft?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Keep Message'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.error,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Clear Draft'),
                    ),
                  ],
                ),
              );

              if (confirm == true) {
                _controller.clearDraft();
              }
            },
            icon: const Icon(Icons.delete_outline, size: 20),
            label: const Text('Clear Draft'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
          ),
        ],

        // 6. Cancel
        TextButton(
          onPressed: () async {
            final shouldPop = await _handleWillPop();
            if (shouldPop && mounted) {
              Navigator.of(context).pop();
            }
          },
          child: const Text('Cancel SMS'),
        ),
      ],
    );
  }

  /// Banner displayed when external SMS composer application has launched.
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
          const Icon(Icons.task_alt, color: AppTheme.secondaryTeal, size: 52),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Messaging Application Opened',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Review the message and use its Send button to complete sending.',
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.secondaryText,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTheme.spacingLarge),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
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
}
