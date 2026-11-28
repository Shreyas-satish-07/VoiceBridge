import 'package:speech_to_text/speech_to_text.dart';

/// Contexts for speech recognition with tailored listening durations and pause tolerances.
enum SpeechRecognitionContext {
  generalCommand,
  contactName,
  phoneNumber,
  emailAddress,
  emailSubject,
  smsMessage,
  emailBody,
  confirmation,
}

/// Configuration values for a [SpeechRecognitionContext].
class SpeechRecognitionConfig {
  final Duration listenFor;
  final Duration pauseFor;
  final ListenMode listenMode;

  const SpeechRecognitionConfig({
    required this.listenFor,
    required this.pauseFor,
    this.listenMode = ListenMode.confirmation,
  });

  /// Resolves the recommended configuration for the given [context].
  static SpeechRecognitionConfig forContext(SpeechRecognitionContext context) {
    switch (context) {
      case SpeechRecognitionContext.generalCommand:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 10),
          pauseFor: Duration(seconds: 2),
          listenMode: ListenMode.confirmation,
        );
      case SpeechRecognitionContext.contactName:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 15),
          pauseFor: Duration(seconds: 3),
          listenMode: ListenMode.confirmation,
        );
      case SpeechRecognitionContext.phoneNumber:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 25),
          pauseFor: Duration(seconds: 5),
          listenMode: ListenMode.dictation,
        );
      case SpeechRecognitionContext.emailAddress:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 40),
          pauseFor: Duration(seconds: 6),
          listenMode: ListenMode.dictation,
        );
      case SpeechRecognitionContext.emailSubject:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 30),
          pauseFor: Duration(seconds: 5),
          listenMode: ListenMode.dictation,
        );
      case SpeechRecognitionContext.smsMessage:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 45),
          pauseFor: Duration(seconds: 5),
          listenMode: ListenMode.dictation,
        );
      case SpeechRecognitionContext.emailBody:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 60),
          pauseFor: Duration(seconds: 6),
          listenMode: ListenMode.dictation,
        );
      case SpeechRecognitionContext.confirmation:
        return const SpeechRecognitionConfig(
          listenFor: Duration(seconds: 10),
          pauseFor: Duration(seconds: 2),
          listenMode: ListenMode.confirmation,
        );
    }
  }
}
