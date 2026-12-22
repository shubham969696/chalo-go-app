import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

class WalletScreen extends StatefulWidget {
  final ApiService api;
  const WalletScreen({super.key, required this.api});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  double _balance = 0;
  double _earnings = 0;
  List<LedgerEntry> _ledger = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.fetchWallet();
      final sum = (data['summary'] as Map?) ?? {};
      setState(() {
        _balance = (data['balance'] as num?)?.toDouble() ?? 0;
        _earnings = (sum['totalEarnings'] as num?)?.toDouble() ?? 0;
        _ledger = (data['ledger'] as List<LedgerEntry>?) ?? [];
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _withdraw(AppStrings s) async {
    final amtCtrl = TextEditingController(text: _balance > 0 ? _balance.toStringAsFixed(0) : '');
    final upiCtrl = TextEditingController(text: 'user@upi');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceBg,
        title: Text(s.isHi ? 'UPI निकासी अनुरोध' : 'UPI Payout Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'राशि (₹)')),
            const SizedBox(height: 10),
            TextField(controller: upiCtrl, decoration: const InputDecoration(labelText: 'UPI ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Request')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
      await widget.api.requestPayout(amt, upiCtrl.text.trim());
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: s.isHi ? '01  /  भुगतान' : '01  /  Payments',
                trailing: IconButton(icon: const Icon(Icons.refresh_rounded, color: AppTheme.textDark), onPressed: _load),
              ),
              const SizedBox(height: 12),
              Text(
                s.isHi ? 'कमाई और भुगतान' : 'Earnings & Payments',
                style: const TextStyle(fontSize: 29, fontWeight: FontWeight.w800, color: AppTheme.textDark),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryGreen))
                    : ListView(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen,
                              borderRadius: BorderRadius.circular(21),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.isHi ? 'उपलब्ध बैलेंस' : 'Available Balance', style: const TextStyle(color: AppTheme.heroSubtext, fontSize: 13)),
                                const SizedBox(height: 4),
                                Text('₹${_balance.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 6),
                                Text('${s.isHi ? "कुल कमाई" : "Total Earnings"}: ₹${_earnings.toStringAsFixed(2)}', style: const TextStyle(color: AppTheme.lime, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 16),
                                FigmaPrimaryButton(
                                  label: s.isHi ? 'UPI निकासी अनुरोध' : 'Request UPI Payout',
                                  onPressed: _balance > 0 ? () => _withdraw(s) : null,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            s.isHi ? 'लेन-देन खाता (Ledger)' : 'Transaction Ledger',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                          const SizedBox(height: 10),
                          if (_ledger.isEmpty)
                            FigmaInfoBanner(
                              icon: Icons.receipt_long_outlined,
                              text: s.isHi ? 'अभी कोई लेन-देन नहीं हुआ है।' : 'No transactions recorded yet.',
                            )
                          else
                            ..._ledger.map((e) => Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppTheme.cardBorder),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: e.entryType == 'credit' ? AppTheme.softGreen : AppTheme.warningBg,
                                          borderRadius: BorderRadius.circular(11),
                                        ),
                                        child: Icon(
                                          e.entryType == 'credit' ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                          size: 18,
                                          color: e.entryType == 'credit' ? AppTheme.emerald : AppTheme.warningText,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(e.description, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                                            Text('Balance: ₹${e.balanceAfter.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '${e.entryType == "credit" ? "+" : "-"}₹${e.amount.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: e.entryType == 'credit' ? AppTheme.emerald : AppTheme.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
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
