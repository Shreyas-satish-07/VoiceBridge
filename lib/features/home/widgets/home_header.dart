import 'package:material_ui/material_ui.dart';
import 'package:voicebridge/core/theme/app_theme.dart';

/// Clean navy-colored application header displaying the VoiceBridge visual identity
/// and respecting Android system status bar insets.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.primaryNavy,
      width: double.infinity,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingMedium,
            vertical: AppTheme.spacingMedium,
          ),
          child: Row(
            children: [
              // Audio wave / voice icon container
              Semantics(
                excludeSemantics: true,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.surface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.graphic_eq,
                    color: AppTheme.onPrimaryNavy,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.spacingMedium),

              // Title and Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      label: 'VoiceBridge',
                      child: const Text(
                        'VoiceBridge',
                        style: TextStyle(
                          color: AppTheme.onPrimaryNavy,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Semantics(
                      label: 'Accessible communication',
                      child: const Text(
                        'Accessible communication',
                        style: TextStyle(
                          color: AppTheme.headerSubtitle,
                          fontSize: 14,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
