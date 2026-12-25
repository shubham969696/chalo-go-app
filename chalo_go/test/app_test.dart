import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chalo_go/services/api_service.dart';
import 'package:chalo_go/screens/login_screen.dart';
import 'package:chalo_go/screens/splash_screen.dart';
import 'package:chalo_go/theme/app_theme.dart';

void main() {
  test('Ride fare estimate splits total, 10% commission, and provider earning', () {
    final f = ApiService.localEstimateRide(distanceKm: 20, detourKm: 0, vehicleType: 'car', seats: 1);
    expect(f.totalAmount, greaterThan(0));
    expect(f.commissionAmount, closeTo(f.totalAmount * 0.10, 0.05));
    expect(f.providerEarning, closeTo(f.totalAmount - f.commissionAmount, 0.05));
  });

  test('Parcel fare estimate includes size, weight, and fragile addon', () {
    final base = ApiService.localEstimateParcel(distanceKm: 15, size: 'small', weightKg: 1, isFragile: false);
    final big = ApiService.localEstimateParcel(distanceKm: 15, size: 'medium', weightKg: 3, isFragile: true);
    expect(big.totalAmount, greaterThan(base.totalAmount));
    expect(big.fragileCharge, 20.0);
  });

  testWidgets('SplashScreen shows animated intro with built-in Start button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SplashScreen(onStart: () {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Chalo Go'), findsOneWidget);
    expect(find.text('शुरू करें'), findsOneWidget);
    expect(find.text('लोकल राइड और पार्सल, एक ही ऐप में।'), findsOneWidget);
  });

  testWidgets('LoginScreen separates Login and Sign Up with password + Gmail OTP', (tester) async {
    final api = ApiService();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: LoginScreen(
          api: api,
          onSuccess: () {},
          onNeedsProfile: () {},
        ),
      ),
    );
    expect(find.text('लॉगिन (Login)'), findsOneWidget);
    expect(find.text('साइनअप (Sign Up)'), findsOneWidget);
    expect(find.text('लॉगिन OTP मंगाएँ'), findsOneWidget);
    expect(find.text('Google अकाउंट से लॉगिन करें'), findsOneWidget);
  });
}
