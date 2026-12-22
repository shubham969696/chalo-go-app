import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'api_service.dart';

/// Handles real Razorpay Checkout modal + server-side HMAC-SHA256 verification.
class RazorpayCheckoutService {
  final ApiService api;
  late final Razorpay _razorpay;

  String? _pendingBookingType;
  String? _pendingBookingId;
  String? _pendingOrderId;
  void Function(String message)? _onSuccess;
  void Function(String error)? _onError;

  RazorpayCheckoutService(this.api) {
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handleSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handleError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  Future<void> startPayment({
    required String bookingType,
    required String bookingId,
    required String description,
    required void Function(String message) onSuccess,
    required void Function(String error) onError,
  }) async {
    _pendingBookingType = bookingType;
    _pendingBookingId = bookingId;
    _onSuccess = onSuccess;
    _onError = onError;

    try {
      final order = await api.createRazorpayOrder(
        bookingType: bookingType,
        bookingId: bookingId,
      );
      _pendingOrderId = order['orderId']?.toString();

      final options = <String, dynamic>{
        'key': order['keyId'],
        'amount': order['amountPaise'],
        'currency': order['currency'] ?? 'INR',
        'name': 'Chalo Go',
        'description': description,
        'order_id': _pendingOrderId,
        'timeout': 300,
        'prefill': {
          'contact': (api.user?.phone ?? '').replaceAll('+91', ''),
          if (api.user?.email != null && api.user!.email!.isNotEmpty) 'email': api.user!.email,
        },
        'theme': {'color': '#12372A'},
      };

      _razorpay.open(options);
    } catch (e) {
      _onError?.call(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _handleSuccess(PaymentSuccessResponse response) async {
    try {
      await api.verifyRazorpayPayment(
        bookingType: _pendingBookingType ?? 'ride',
        bookingId: _pendingBookingId ?? '',
        razorpayOrderId: response.orderId ?? _pendingOrderId ?? '',
        razorpayPaymentId: response.paymentId ?? '',
        razorpaySignature: response.signature ?? '',
        method: 'upi',
      );
      _onSuccess?.call('✅ Razorpay भुगतान सफल और सत्यापित!');
    } catch (e) {
      _onError?.call(
        'भुगतान सत्यापन में समस्या: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  void _handleError(PaymentFailureResponse response) {
    _onError?.call(response.message ?? 'भुगतान रद्द या विफल हो गया।');
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    _onError?.call('चयनित वॉलेट: ${response.walletName ?? "External Wallet"}');
  }

  void dispose() {
    _razorpay.clear();
  }
}
