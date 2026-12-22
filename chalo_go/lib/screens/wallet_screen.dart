import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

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
      setState(() => _loading = false);
    }
  }

  Future<void> _withdraw(AppStrings s) async {
    final amtCtrl = TextEditingController(text: _balance > 0 ? _balance.toStringAsFixed(0) : '');
    final upiCtrl = TextEditingController(text: 'user@upi');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(s.isHi ? 'UPI निकासी अनुरोध (मॉक)' : 'Mock UPI Payout Request'),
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
      appBar: AppBar(
        title: Text(s.navWallet),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryGreen,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.isHi ? 'उपलब्ध बैलेंस' : 'Available Balance', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text('₹${_balance.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      Text('${s.isHi ? "कुल कमाई" : "Total Earnings"}: ₹${_earnings.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFFD7EFE4), fontSize: 13)),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: 190,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.saffron),
                          onPressed: _balance > 0 ? () => _withdraw(s) : null,
                          icon: const Icon(Icons.account_balance),
                          label: Text(s.isHi ? 'निकासी अनुरोध' : 'Withdraw UPI'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(s.isHi ? 'लेन-देन खाता (Wallet Ledger)' : 'Immutable Wallet Ledger', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_ledger.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(s.isHi ? 'अभी कोई लेन-देन नहीं हुआ है।' : 'No transactions recorded yet.', textAlign: TextAlign.center),
                    ),
                  )
                else
                  ..._ledger.map((e) => Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: e.entryType == 'credit' ? AppTheme.softGreen : AppTheme.softSaffron,
                            child: Icon(
                              e.entryType == 'credit' ? Icons.arrow_downward : Icons.arrow_upward,
                              color: e.entryType == 'credit' ? AppTheme.emerald : AppTheme.saffron,
                            ),
                          ),
                          title: Text(e.description, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text('Balance: ₹${e.balanceAfter.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11)),
                          trailing: Text(
                            '${e.entryType == "credit" ? "+" : "-"}₹${e.amount.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: e.entryType == 'credit' ? AppTheme.emerald : AppTheme.danger,
                            ),
                          ),
                        ),
                      )),
              ],
            ),
    );
  }
}
