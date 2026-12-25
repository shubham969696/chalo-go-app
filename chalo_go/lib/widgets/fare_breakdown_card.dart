import 'package:material_ui/material_ui.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class FareBreakdownCard extends StatelessWidget {
  final FareBreakdown fare;
  final AppStrings s;

  const FareBreakdownCard({super.key, required this.fare, required this.s});

  Widget _row(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: bold ? 14 : 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: color ?? (bold ? AppTheme.textDark : AppTheme.textMuted),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 16 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? (bold ? AppTheme.textDark : AppTheme.textDark),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = (fare.commissionRate * 100).round();
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row(s.baseFare, '₹${fare.baseFare.toStringAsFixed(0)}'),
          _row('${s.distanceCharge} (${fare.distanceKm} km)', '₹${fare.distanceCharge.toStringAsFixed(0)}'),
          if (fare.detourCharge > 0)
            _row('${s.detourCharge} (${fare.detourKm} km)', '₹${fare.detourCharge.toStringAsFixed(0)}'),
          if (fare.sizeCharge > 0)
            _row(s.isHi ? 'आकार शुल्क' : 'Size Charge', '₹${fare.sizeCharge.toStringAsFixed(0)}'),
          if (fare.weightCharge > 0)
            _row(s.isHi ? 'वज़न शुल्क' : 'Weight Charge', '₹${fare.weightCharge.toStringAsFixed(0)}'),
          if (fare.fragileCharge > 0)
            _row(s.isHi ? 'नाज़ुक हैंडलिंग' : 'Fragile Handling', '₹${fare.fragileCharge.toStringAsFixed(0)}'),
          const Divider(height: 18, color: AppTheme.cardBorder),
          _row(s.totalPayable, '₹${fare.totalAmount.toStringAsFixed(0)}', bold: true),
          _row('${s.platformCommission} ($pct%)', '₹${fare.commissionAmount.toStringAsFixed(0)}', color: AppTheme.saffron),
          _row(s.providerEarning, '₹${fare.providerEarning.toStringAsFixed(0)}', color: AppTheme.emerald),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppTheme.softGreen,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              s.pilotDisclaimer,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
