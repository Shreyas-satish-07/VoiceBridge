import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/communication/screens/email_composition_screen.dart';
import 'package:voicebridge/features/communication/screens/sms_composition_screen.dart';
import 'package:voicebridge/features/contacts/controllers/recipient_selection_controller.dart';
import 'package:voicebridge/features/contacts/models/recipient.dart';
import 'package:voicebridge/features/contacts/services/contacts_service.dart';
import 'package:voicebridge/features/contacts/widgets/contact_candidate_tile.dart';
import 'package:voicebridge/features/home/widgets/voice_action_button.dart';

/// Screen enabling accessible voice-based and manual recipient selection
/// for SMS and Email communication workflows.
class RecipientSelectionScreen extends StatefulWidget {
  final CommunicationType communicationType;
  final RecipientSelectionController? controller;
  final bool isChangeRecipient;

  const RecipientSelectionScreen({
    super.key,
    required this.communicationType,
    this.controller,
    this.isChangeRecipient = false,
  });

  @override
  State<RecipientSelectionScreen> createState() =>
      _RecipientSelectionScreenState();
}

class _RecipientSelectionScreenState extends State<RecipientSelectionScreen>
    with WidgetsBindingObserver {
  late final RecipientSelectionController _controller;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _manualInputController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller =
        widget.controller ??
        RecipientSelectionController(
          communicationType: widget.communicationType,
        );

    // Auto-start the recipient workflow after the first layout frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.startWorkflow();
    });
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
    _searchController.dispose();
    _manualInputController.dispose();
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  String get _screenTitle => widget.communicationType == CommunicationType.sms
      ? 'SMS Recipient'
      : 'Email Recipient';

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
        appBar: AppBar(
          title: Text(_screenTitle),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Cancel and return to home',
            onPressed: () {
              _controller.cancelWorkflow();
              Navigator.of(context).pop();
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
                // 1. Spoken Instruction / Status Banner
                _buildStatusBanner(),

                const SizedBox(height: AppTheme.spacingMedium),

                // 2. Central Voice Action Microphone Button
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

                // 3. Live Speech Transcript Display
                _buildTranscriptArea(),

                const SizedBox(height: AppTheme.spacingLarge),

                // 4. Dynamic Workflow Content based on active state
                ValueListenableBuilder<RecipientSelectionState>(
                  valueListenable: _controller.stateNotifier,
                  builder: (context, state, _) {
                    return _buildWorkflowBody(state);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the high-contrast status and spoken instructions banner.
  Widget _buildStatusBanner() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.statusMessageNotifier,
      builder: (context, statusMsg, _) {
        final text = statusMsg.isNotEmpty
            ? statusMsg
            : 'Select a recipient for your message.';

        return Semantics(
          liveRegion: true,
          label: 'Current instruction: $text',
          child: Container(
            padding: const EdgeInsets.all(AppTheme.spacingMedium),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border, width: 1.5),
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

  /// Builds the real-time speech transcript card.
  Widget _buildTranscriptArea() {
    return ValueListenableBuilder<String>(
      valueListenable: _controller.currentTranscript,
      builder: (context, transcript, _) {
        final hasTranscript = transcript.trim().isNotEmpty;
        if (!hasTranscript) return const SizedBox.shrink();

        return Semantics(
          liveRegion: true,
          label: 'Spoken transcript: $transcript',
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

  /// Builds the active workflow section depending on the current state.
  Widget _buildWorkflowBody(RecipientSelectionState state) {
    switch (state) {
      case RecipientSelectionState.confirmingRecipient:
        return _buildConfirmationCard();

      case RecipientSelectionState.confirmed:
        return _buildConfirmedSuccessCard();

      case RecipientSelectionState.permissionDenied:
        return _buildPermissionDeniedCard();

      case RecipientSelectionState.selectingCandidate:
      case RecipientSelectionState.listeningForCandidateChoice:
        return _buildCandidateList();

      case RecipientSelectionState.selectingDestination:
      case RecipientSelectionState.listeningForDestinationChoice:
        return _buildDestinationSelection();

      case RecipientSelectionState.manualEntry:
        return _buildManualEntryForm();

      case RecipientSelectionState.suggestingEmails:
        return _buildEmailSuggestionsCard();

      case RecipientSelectionState.cancelled:
        return _buildCancelledCard();

      default:
        return _buildDefaultSearchAndOptions();
    }
  }

  /// Email Suggestions Card displaying nearest matching saved contacts.
  Widget _buildEmailSuggestionsCard() {
    return ValueListenableBuilder<List<EmailSuggestion>>(
      valueListenable: _controller.emailSuggestionsNotifier,
      builder: (context, suggestions, _) {
        final entered = _controller.pendingManualEmail ?? '';

        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.secondaryTeal, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.contact_mail_outlined,
                    color: AppTheme.secondaryTeal,
                    size: 26,
                  ),
                  SizedBox(width: AppTheme.spacingSmall),
                  Expanded(
                    child: Text(
                      'Saved Email Suggestions',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.spacingSmall),
              const Text(
                'We found saved contacts that match your speech. Tap one to select, or keep your entered address below:',
                style: TextStyle(fontSize: 14, color: AppTheme.secondaryText),
              ),
              const SizedBox(height: AppTheme.spacingMedium),

              for (int i = 0; i < suggestions.length && i < 5; i++) ...[
                Semantics(
                  button: true,
                  label:
                      'Suggestion ${i + 1}: ${suggestions[i].contactName ?? "Unknown"} ${suggestions[i].email}. Tap to select.',
                  child: OutlinedButton(
                    onPressed: () =>
                        _controller.selectEmailSuggestion(suggestions[i]),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(
                        double.infinity,
                        AppTheme.minTouchTargetSize,
                      ),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.all(AppTheme.spacingMedium),
                      side: const BorderSide(
                        color: AppTheme.border,
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${i + 1}.',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(width: AppTheme.spacingSmall),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (suggestions[i].contactName != null)
                                Text(
                                  suggestions[i].contactName!,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryText,
                                  ),
                                ),
                              Text(
                                suggestions[i].email,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.secondaryTeal,
                                ),
                              ),
                              Text(
                                suggestions[i].label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppTheme.secondaryTeal,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSmall),
              ],

              const SizedBox(height: AppTheme.spacingMedium),

              // Use My Entered Address Button
              if (entered.isNotEmpty) ...[
                Semantics(
                  button: true,
                  label: 'Use my entered address: $entered',
                  child: ElevatedButton.icon(
                    onPressed: () => _controller.proceedWithEnteredEmail(),
                    icon: const Icon(Icons.arrow_forward, size: 22),
                    label: Text(
                      'Use My Entered Address: $entered',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(
                        double.infinity,
                        AppTheme.minTouchTargetSize,
                      ),
                      backgroundColor: AppTheme.primaryNavy,
                      foregroundColor: AppTheme.onPrimaryNavy,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTheme.spacingSmall + 4,
                        horizontal: AppTheme.spacingMedium,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSmall),
              ],

              // Retry Manual Entry Button
              OutlinedButton.icon(
                onPressed: () => _controller.switchToManualEntry(),
                icon: const Icon(Icons.edit, size: 20),
                label: const Text('Edit / Re-enter Address'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize,
                  ),
                  foregroundColor: AppTheme.primaryNavy,
                  side: const BorderSide(color: AppTheme.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              const SizedBox(height: AppTheme.spacingSmall),

              // Cancel Button
              TextButton(
                onPressed: () => _controller.cancelWorkflow(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Explicit Recipient Confirmation Card.
  Widget _buildConfirmationCard() {
    return ValueListenableBuilder<ConfirmedRecipient?>(
      valueListenable: _controller.confirmedRecipientNotifier,
      builder: (context, recipient, _) {
        if (recipient == null) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.secondaryTeal, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: AppTheme.secondaryTeal,
                    size: 26,
                  ),
                  SizedBox(width: AppTheme.spacingSmall),
                  Text(
                    'Confirm Recipient',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.spacingMedium),

              // Name
              if (recipient.displayName != null) ...[
                Text(
                  recipient.displayName!,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 4),
              ],

              // Destination
              Text(
                recipient.destination,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.secondaryTeal,
                ),
              ),

              if (recipient.label != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Type: ${recipient.label}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.secondaryText,
                  ),
                ),
              ],

              const SizedBox(height: AppTheme.spacingLarge),

              // Confirm Button
              Semantics(
                button: true,
                label: 'Confirm recipient ${recipient.presentationName}',
                child: ElevatedButton.icon(
                  onPressed: () => _controller.confirmRecipientExplicitly(),
                  icon: const Icon(Icons.check, size: 24),
                  label: const Text(
                    'Confirm Recipient',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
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

              // Reject / Choose Again Button
              Semantics(
                button: true,
                label: 'Change recipient or choose again',
                child: OutlinedButton.icon(
                  onPressed: () => _controller.askRecipientName(),
                  icon: const Icon(Icons.refresh, size: 22),
                  label: const Text(
                    'Change / Retry',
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
              ),
            ],
          ),
        );
      },
    );
  }

  /// Recipient Confirmed Success Card.
  Widget _buildConfirmedSuccessCard() {
    return ValueListenableBuilder<ConfirmedRecipient?>(
      valueListenable: _controller.confirmedRecipientNotifier,
      builder: (context, recipient, _) {
        final presentation = recipient?.presentationName ?? 'Selected contact';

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
                Icons.task_alt,
                color: AppTheme.secondaryTeal,
                size: 52,
              ),
              const SizedBox(height: AppTheme.spacingSmall),
              const Text(
                'Recipient Confirmed!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppTheme.spacingSmall),
              Text(
                presentation,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppTheme.spacingMedium),
              Container(
                padding: const EdgeInsets.all(AppTheme.spacingSmall + 4),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  widget.communicationType == CommunicationType.sms
                      ? 'Recipient confirmed. You can now compose and dictate your SMS message.'
                      : 'Recipient confirmed. You can now compose and dictate your email.',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.secondaryText,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppTheme.spacingLarge),
              Semantics(
                button: true,
                label: widget.isChangeRecipient
                    ? 'Select this recipient and return to draft'
                    : (widget.communicationType == CommunicationType.sms
                          ? 'Proceed to compose SMS message'
                          : 'Proceed to compose email message'),
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (recipient != null) {
                      if (widget.isChangeRecipient) {
                        Navigator.of(context).pop(recipient);
                      } else {
                        if (widget.communicationType == CommunicationType.sms) {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) =>
                                  SmsCompositionScreen(recipient: recipient),
                            ),
                          );
                        } else {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) =>
                                  EmailCompositionScreen(recipient: recipient),
                            ),
                          );
                        }
                      }
                    }
                  },
                  icon: const Icon(Icons.edit_note, size: 24),
                  label: Text(
                    widget.isChangeRecipient
                        ? 'Select This Recipient'
                        : (widget.communicationType == CommunicationType.sms
                              ? 'Compose SMS Message'
                              : 'Compose Email Message'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(
                      double.infinity,
                      AppTheme.minTouchTargetSize,
                    ),
                    backgroundColor: AppTheme.secondaryTeal,
                    foregroundColor: AppTheme.onSecondaryTeal,
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spacingSmall),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    AppTheme.minTouchTargetSize,
                  ),
                  foregroundColor: AppTheme.primaryNavy,
                ),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Permission Denied Card.
  Widget _buildPermissionDeniedCard() {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMedium),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: AppTheme.error, size: 24),
              SizedBox(width: AppTheme.spacingSmall),
              Text(
                'Contacts Permission Required',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Contacts access is needed to search saved contacts. You can enter the recipient manually or enable permission in Settings.',
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppTheme.spacingLarge),
          ElevatedButton.icon(
            onPressed: () => _controller.switchToManualEntry(),
            icon: const Icon(Icons.edit, size: 22),
            label: const Text('Enter Recipient Manually'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.onPrimaryNavy,
            ),
          ),
          const SizedBox(height: AppTheme.spacingSmall),
          OutlinedButton.icon(
            onPressed: () => _controller.openSettings(),
            icon: const Icon(Icons.settings, size: 22),
            label: const Text('Open Android Settings'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              foregroundColor: AppTheme.primaryNavy,
              side: const BorderSide(color: AppTheme.border, width: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  /// Numbered Candidate List.
  Widget _buildCandidateList() {
    return ValueListenableBuilder<List<ContactCandidate>>(
      valueListenable: _controller.candidatesNotifier,
      builder: (context, candidates, _) {
        if (candidates.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Select a Contact (${candidates.length} found):',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryText,
              ),
            ),
            const SizedBox(height: AppTheme.spacingSmall),
            for (int i = 0; i < candidates.length && i < 5; i++) ...[
              ContactCandidateTile(
                index: i + 1,
                candidate: candidates[i],
                communicationType: widget.communicationType,
                onTap: () => _controller.selectCandidate(candidates[i]),
              ),
              const SizedBox(height: AppTheme.spacingSmall),
            ],
            const SizedBox(height: AppTheme.spacingSmall),
            TextButton.icon(
              onPressed: () => _controller.switchToManualEntry(),
              icon: const Icon(Icons.edit, size: 20),
              label: const Text('Or enter recipient manually'),
            ),
          ],
        );
      },
    );
  }

  /// Destination Selection for Contact with multiple numbers/emails.
  Widget _buildDestinationSelection() {
    return ValueListenableBuilder<ContactCandidate?>(
      valueListenable: _controller.selectedCandidateNotifier,
      builder: (context, candidate, _) {
        if (candidate == null) return const SizedBox.shrink();

        final destinations = candidate.destinationsFor(
          widget.communicationType,
        );

        return Container(
          padding: const EdgeInsets.all(AppTheme.spacingMedium),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose destination for ${candidate.displayName}:',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryText,
                ),
              ),
              const SizedBox(height: AppTheme.spacingMedium),
              for (int i = 0; i < destinations.length; i++) ...[
                Semantics(
                  button: true,
                  label:
                      'Option ${i + 1}: ${destinations[i].label}, ${destinations[i].value}. Tap to select.',
                  child: OutlinedButton(
                    onPressed: () {
                      _controller.selectCandidate(
                        ContactCandidate(
                          id: candidate.id,
                          displayName: candidate.displayName,
                          phoneNumbers:
                              widget.communicationType == CommunicationType.sms
                              ? [destinations[i]]
                              : candidate.phoneNumbers,
                          emails:
                              widget.communicationType ==
                                  CommunicationType.email
                              ? [destinations[i]]
                              : candidate.emails,
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(
                        double.infinity,
                        AppTheme.minTouchTargetSize,
                      ),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.all(AppTheme.spacingMedium),
                      side: const BorderSide(
                        color: AppTheme.border,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${i + 1}.',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        const SizedBox(width: AppTheme.spacingSmall),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                destinations[i].label,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.secondaryText,
                                ),
                              ),
                              Text(
                                destinations[i].value,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSmall),
              ],
            ],
          ),
        );
      },
    );
  }

  /// Manual Entry Form.
  Widget _buildManualEntryForm() {
    final isSms = widget.communicationType == CommunicationType.sms;

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMedium),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isSms ? Icons.phone_android : Icons.email,
                color: AppTheme.primaryNavy,
                size: 24,
              ),
              const SizedBox(width: AppTheme.spacingSmall),
              Text(
                isSms ? 'Enter Phone Number' : 'Enter Email Address',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spacingMedium),

          TextField(
            controller: _manualInputController,
            keyboardType: isSms
                ? TextInputType.phone
                : TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: isSms
                  ? 'Phone number (e.g. +91 9876543210)'
                  : 'Email address',
              hintText: isSms ? 'Enter digits' : 'name@example.com',
              border: const OutlineInputBorder(),
              focusedBorder: const OutlineInputBorder(
                borderSide: BorderSide(color: AppTheme.secondaryTeal, width: 2),
              ),
            ),
          ),

          ValueListenableBuilder<String?>(
            valueListenable: _controller.errorMessageNotifier,
            builder: (context, errorMsg, _) {
              if (errorMsg == null) return const SizedBox.shrink();

              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  errorMsg,
                  style: const TextStyle(
                    color: AppTheme.error,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: AppTheme.spacingMedium),

          ElevatedButton(
            onPressed: () {
              final raw = _manualInputController.text.trim();
              if (raw.isNotEmpty) {
                _controller.submitManualRecipient(raw);
              }
            },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.secondaryTeal,
              foregroundColor: AppTheme.onSecondaryTeal,
            ),
            child: const Text('Confirm Manual Entry'),
          ),

          const SizedBox(height: AppTheme.spacingSmall),

          TextButton(
            onPressed: () => _controller.askRecipientName(),
            child: const Text('Back to Search Contacts'),
          ),
        ],
      ),
    );
  }

  /// Default Search and Options area.
  Widget _buildDefaultSearchAndOptions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Contact Name Typed Search Field
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'Search contact by name',
            hintText: 'Type name and tap search',
            prefixIcon: const Icon(Icons.search, color: AppTheme.primaryNavy),
            suffixIcon: IconButton(
              icon: const Icon(Icons.send, color: AppTheme.secondaryTeal),
              onPressed: () {
                final text = _searchController.text.trim();
                if (text.isNotEmpty) {
                  _controller.startWorkflow();
                }
              },
            ),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (text) {
            if (text.trim().isNotEmpty) {
              _controller.startWorkflow();
            }
          },
        ),

        const SizedBox(height: AppTheme.spacingMedium),

        OutlinedButton.icon(
          onPressed: () => _controller.switchToManualEntry(),
          icon: const Icon(Icons.edit, size: 20),
          label: const Text('Enter Recipient Manually'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(
              double.infinity,
              AppTheme.minTouchTargetSize,
            ),
            foregroundColor: AppTheme.primaryNavy,
            side: const BorderSide(color: AppTheme.border, width: 1.5),
          ),
        ),
      ],
    );
  }

  Widget _buildCancelledCard() {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLarge),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        children: [
          const Icon(Icons.cancel_outlined, color: AppTheme.error, size: 48),
          const SizedBox(height: AppTheme.spacingSmall),
          const Text(
            'Selection Cancelled',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryText,
            ),
          ),
          const SizedBox(height: AppTheme.spacingMedium),
          ElevatedButton(
            onPressed: () => _controller.askRecipientName(),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                AppTheme.minTouchTargetSize,
              ),
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: AppTheme.onPrimaryNavy,
            ),
            child: const Text('Try Again'),
          ),
        ],
      ),
    );
  }
}
