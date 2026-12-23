import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

class IfscDetails {
  final String ifsc;
  final String bankName;
  final String branch;
  final String address;
  final String city;
  final String district;
  final String state;
  final bool upi;
  final bool imps;
  final bool neft;
  final bool rtgs;

  const IfscDetails({
    required this.ifsc,
    required this.bankName,
    required this.branch,
    required this.address,
    required this.city,
    required this.district,
    required this.state,
    required this.upi,
    required this.imps,
    required this.neft,
    required this.rtgs,
  });
}

class PinOffice {
  final String name;
  final String branchType;
  final String deliveryStatus;
  final String block;
  final String district;
  final String state;
  final String pincode;

  const PinOffice({
    required this.name,
    required this.branchType,
    required this.deliveryStatus,
    required this.block,
    required this.district,
    required this.state,
    required this.pincode,
  });
}

class PincodeResult {
  final String pincode;
  final String district;
  final String state;
  final List<PinOffice> offices;

  const PincodeResult({
    required this.pincode,
    required this.district,
    required this.state,
    required this.offices,
  });
}

/// Free zero-key India APIs integrated from `public-apis/public-apis` (verified live):
/// - Razorpay IFSC API (`https://ifsc.razorpay.com/{CODE}`)
/// - PostalPinCode API (`https://api.postalpincode.in/pincode/{PIN}`)
class IndiaApisService {
  static bool isValidIfsc(String code) {
    return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(code.trim().toUpperCase());
  }

  static bool isValidPincode(String pin) {
    return RegExp(r'^[1-9][0-9]{5}$').hasMatch(pin.trim());
  }

  /// Verifies an Indian bank IFSC code via ChaloGo server proxy (with direct Razorpay IFSC fallback).
  static Future<IfscDetails?> lookupIfsc(ApiService api, String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (!isValidIfsc(code)) return null;

    if (!api.demoMode) {
      try {
        final uri = Uri.parse('${api.baseUrl}/api/utils/ifsc/$code');
        final res = await http.get(uri).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final b = (data['bank'] as Map).cast<String, dynamic>();
          return IfscDetails(
            ifsc: b['ifsc']?.toString() ?? code,
            bankName: b['bankName']?.toString() ?? '',
            branch: b['branch']?.toString() ?? '',
            address: b['address']?.toString() ?? '',
            city: b['city']?.toString() ?? '',
            district: b['district']?.toString() ?? '',
            state: b['state']?.toString() ?? '',
            upi: b['upi'] == true,
            imps: b['imps'] == true,
            neft: b['neft'] == true,
            rtgs: b['rtgs'] == true,
          );
        }
        if (res.statusCode == 404) return null;
      } catch (_) {}
    }

    // Direct zero-key Razorpay IFSC fallback
    try {
      final res = await http
          .get(Uri.parse('https://ifsc.razorpay.com/$code'))
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body) as Map<String, dynamic>;
        return IfscDetails(
          ifsc: d['IFSC']?.toString() ?? code,
          bankName: d['BANK']?.toString() ?? '',
          branch: d['BRANCH']?.toString() ?? '',
          address: d['ADDRESS']?.toString() ?? '',
          city: d['CITY']?.toString() ?? '',
          district: d['DISTRICT']?.toString() ?? '',
          state: d['STATE']?.toString() ?? '',
          upi: d['UPI'] == true,
          imps: d['IMPS'] == true,
          neft: d['NEFT'] == true,
          rtgs: d['RTGS'] == true,
        );
      }
    } catch (_) {}
    return null;
  }

  /// Looks up Indian post offices, district & state for any 6-digit PIN code.
  static Future<PincodeResult?> lookupPincode(ApiService api, String rawPin) async {
    final pin = rawPin.trim();
    if (!isValidPincode(pin)) return null;

    if (!api.demoMode) {
      try {
        final uri = Uri.parse('${api.baseUrl}/api/utils/pincode/$pin');
        final res = await http.get(uri).timeout(const Duration(seconds: 7));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final list = ((data['offices'] as List?) ?? []).map((item) {
            final o = (item as Map).cast<String, dynamic>();
            return PinOffice(
              name: o['name']?.toString() ?? '',
              branchType: o['branchType']?.toString() ?? '',
              deliveryStatus: o['deliveryStatus']?.toString() ?? '',
              block: o['block']?.toString() ?? '',
              district: o['district']?.toString() ?? '',
              state: o['state']?.toString() ?? '',
              pincode: o['pincode']?.toString() ?? pin,
            );
          }).toList();
          if (list.isNotEmpty) {
            return PincodeResult(
              pincode: pin,
              district: data['district']?.toString() ?? list.first.district,
              state: data['state']?.toString() ?? list.first.state,
              offices: list,
            );
          }
        }
        if (res.statusCode == 404) return null;
      } catch (_) {}
    }

    // Direct zero-key PostalPinCode fallback
    try {
      final res = await http
          .get(Uri.parse('https://api.postalpincode.in/pincode/$pin'))
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        final arr = jsonDecode(res.body) as List;
        if (arr.isNotEmpty) {
          final entry = (arr.first as Map).cast<String, dynamic>();
          if (entry['Status'] == 'Success' && entry['PostOffice'] is List) {
            final list = (entry['PostOffice'] as List).map((item) {
              final o = (item as Map).cast<String, dynamic>();
              return PinOffice(
                name: o['Name']?.toString() ?? '',
                branchType: o['BranchType']?.toString() ?? '',
                deliveryStatus: o['DeliveryStatus']?.toString() ?? '',
                block: o['Block']?.toString() ?? '',
                district: o['District']?.toString() ?? '',
                state: o['State']?.toString() ?? '',
                pincode: o['Pincode']?.toString() ?? pin,
              );
            }).toList();
            if (list.isNotEmpty) {
              return PincodeResult(
                pincode: pin,
                district: list.first.district,
                state: list.first.state,
                offices: list,
              );
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
