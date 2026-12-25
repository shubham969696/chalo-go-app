import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Exact Figma Welcome screen (`2:134`): Deep forest green (#15352B),
/// schematic lime route map, bold Devanagari hero headline, lime CTA button.
class WelcomeScreen extends StatelessWidget {
  final VoidCallback onStart;

  const WelcomeScreen({super.key, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryGreen,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              const ChaloGoWordmark(dark: true, fontSize: 28),
              const SizedBox(height: 16),
              const FigmaSchematicRouteMap(height: 210),
              const SizedBox(height: 18),
              const Text(
                'चलो साथ,\nआगे बढ़ें!',
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'लोकल राइड और पार्सल, एक ही ऐप में।',
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.heroSubtext,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              const FigmaPill(
                label: 'राइड लें · सीट दें · पार्सल भेजें',
                background: AppTheme.lime,
                foreground: AppTheme.textDark,
              ),
              const Spacer(),
              FigmaPrimaryButton(
                label: 'शुरू करें',
                onPressed: onStart,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
