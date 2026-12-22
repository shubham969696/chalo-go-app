import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTheme.primaryGreen,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ChaloGoWordmark(dark: true, fontSize: 32),
            SizedBox(height: 10),
            Text(
              'चलो साथ, आगे बढ़ें!',
              style: TextStyle(color: AppTheme.heroSubtext, fontSize: 17, fontWeight: FontWeight.w500),
            ),
            SizedBox(height: 28),
            CircularProgressIndicator(color: AppTheme.lime, strokeWidth: 2.5),
          ],
        ),
      ),
    );
  }
}
