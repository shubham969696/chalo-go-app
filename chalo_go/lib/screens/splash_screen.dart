import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryGreen,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(Icons.directions_car_filled_rounded, size: 52, color: Colors.white),
              ),
              const SizedBox(height: 24),
              const Text(
                'Chalo Go',
                style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 0.6),
              ),
              const SizedBox(height: 8),
              const Text(
                'चलो साथ, आगे बढ़ें!',
                style: TextStyle(color: Color(0xFFD7EFE4), fontSize: 18, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 28),
              const CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            ],
          ),
        ),
      ),
    );
  }
}
