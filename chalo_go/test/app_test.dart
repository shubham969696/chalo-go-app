import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chalo_go/services/api_service.dart';
import 'package:chalo_go/screens/login_screen.dart';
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

  testWidgets('LoginScreen renders Hindi branding and OTP send button', (tester) async {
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
    expect(find.text('Chalo Go'), findsOneWidget);
    expect(find.text('चलो साथ, आगे बढ़ें!'), findsOneWidget);
    expect(find.text('OTP भेजें'), findsOneWidget);
  });
}



