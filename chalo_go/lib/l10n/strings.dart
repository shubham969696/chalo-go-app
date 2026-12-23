class AppStrings {
  final String lang;
  const AppStrings(this.lang);
  bool get isHi => lang != 'en';

  String get appName => 'Chalo Go';
  String get tagline => isHi ? 'चलो साथ, आगे बढ़ें!' : 'Move together, go further!';
  String get subtitle => isHi
      ? 'एक ही अकाउंट से राइड और पार्सल सेवा'
      : 'One account for local rides & parcels';

  // Auth
  String get loginTitle => isHi ? 'मोबाइल नंबर से लॉगिन करें' : 'Login with Mobile Number';
  String get mobileHint => isHi ? '10 अंकों का मोबाइल नंबर' : '10-digit mobile number';
  String get sendOtp => isHi ? 'OTP भेजें' : 'Send OTP';
  String get enterOtp => isHi ? '6 अंकों का OTP दर्ज करें' : 'Enter 6-digit OTP';
  String get verifyOtp => isHi ? 'सत्यापित करें और आगे बढ़ें' : 'Verify & Continue';
  String get demoModeNote => isHi
      ? 'पायलट मोड: टेस्ट OTP नीचे दिखाया जाता है।'
      : 'Pilot mode: test OTP is displayed below.';

  // Home 4 Main Options (PDF Section 3)
  String get findRide => isHi ? 'राइड खोजें' : 'Find Ride';
  String get findRideSub => isHi ? 'रूट मैचिंग के साथ सीट बुक करें' : 'Match your route & book seat';
  String get offerRide => isHi ? 'राइड दें' : 'Offer Ride';
  String get offerRideSub => isHi ? 'खाली सीट पोस्ट करें और कमाएँ' : 'Post empty seats & earn';
  String get sendParcel => isHi ? 'पार्सल भेजें' : 'Send Parcel';
  String get sendParcelSub => isHi ? 'सीधा सुरक्षित पार्सल भेजें' : 'Direct verified delivery';
  String get deliverParcel => isHi ? 'पार्सल पहुँचाएँ' : 'Deliver Parcel';
  String get deliverParcelSub => isHi ? 'अपने रूट पर पार्सल स्वीकार करें' : 'Carry parcels on your route';

  // Navigation
  String get navHome => isHi ? 'होम' : 'Home';
  String get navBookings => isHi ? 'बुकिंग' : 'Bookings';
  String get navWallet => isHi ? 'वॉलेट' : 'Wallet';
  String get navProfile => isHi ? 'प्रोफाइल' : 'Profile';

  // Fare Transparency
  String get totalPayable => isHi ? 'ग्राहक का कुल भुगतान' : 'Total Customer Payable';
  String get platformCommission => isHi ? 'ऐप शुल्क / कमीशन' : 'Platform Commission';
  String get providerEarning => isHi ? 'सेवा प्रदाता की अनुमानित कमाई' : 'Provider Est. Earning';
  String get baseFare => isHi ? 'आधार शुल्क' : 'Base Fare';
  String get distanceCharge => isHi ? 'दूरी शुल्क' : 'Distance Charge';
  String get detourCharge => isHi ? 'अतिरिक्त रूट शुल्क' : 'Extra Detour Charge';
  String get pilotDisclaimer => isHi
      ? 'केवल उदाहरण / पायलट गणना — अंतिम व्यावसायिक दर नहीं।'
      : 'Pilot estimate only — not final commercial/legal rate.';

  String statusLabel(String status) {
    switch (status) {
      case 'open':
        return isHi ? 'उपलब्ध' : 'Open';
      case 'requested':
        return isHi ? 'अनुरोध भेजा' : 'Requested';
      case 'accepted':
        return isHi ? 'स्वीकार किया' : 'Accepted';
      case 'payment_pending':
        return isHi ? 'भुगतान बाकी' : 'Payment Pending';
      case 'confirmed':
        return isHi ? 'बुकिंग पक्की' : 'Confirmed';
      case 'in_progress':
        return isHi ? 'यात्रा चल रही' : 'In Progress';
      case 'completed':
        return isHi ? 'पूरी हुई' : 'Completed';
      case 'pickup_pending':
        return isHi ? 'पिकअप बाकी' : 'Pickup Pending';
      case 'picked_up':
      case 'in_transit':
        return isHi ? 'रास्ते में' : 'In Transit';
      case 'delivered':
        return isHi ? 'डिलीवरी पूरी' : 'Delivered';
      case 'cancelled':
        return isHi ? 'रद्द' : 'Cancelled';
      case 'cash_on_ride':
        return isHi ? 'कैश भुगतान चुना गया' : 'Cash on Ride';
      case 'cash_on_delivery':
        return isHi ? 'कैश ऑन डिलीवरी' : 'Cash on Delivery';
      case 'paid':
        return isHi ? 'भुगतान पूरा' : 'Paid';
      default:
        return status;
    }
  }
}
