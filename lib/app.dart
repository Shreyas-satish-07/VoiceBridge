import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';
import 'package:voicebridge/features/home/screens/home_screen.dart';

/// VoiceBridge Application Root
class VoiceBridgeApp extends StatelessWidget {
  const VoiceBridgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceBridge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: const HomeScreen(),
    );
  }
}
