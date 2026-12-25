import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/india_apis_service.dart';
import '../theme/app_theme.dart';
import '../widgets/figma_widgets.dart';

/// Complete list of major Indian banks (PSU, Private, Small Finance & Payments Banks).
const List<String> kIndianBanks = [
  'State Bank of India (SBI)',
  'HDFC Bank',
  'ICICI Bank',
  'Axis Bank',
  'Punjab National Bank (PNB)',
  'Bank of Baroda',
  'Canara Bank',
  'Union Bank of India',
  'Kotak Mahindra Bank',
  'Indian Bank',
  'Central Bank of India',
  'Bank of India (BOI)',
  'IDBI Bank',
  'IndusInd Bank',
  'Yes Bank',
  'Federal Bank',
  'Bandhan Bank',
  'IDFC FIRST Bank',
  'AU Small Finance Bank',
  'Punjab & Sind Bank',
  'UCO Bank',
  'Indian Overseas Bank (IOB)',
  'Bank of Maharashtra',
  'India Post Payments Bank (IPPB)',
  'Airtel Payments Bank',
  'Paytm Payments Bank',
  'Jio Payments Bank',
  'Fino Payments Bank',
  'Karnataka Bank',
  'South Indian Bank',
  'Karur Vysya Bank',
  'RBL Bank',
  'City Union Bank',
  'Tamilnad Mercantile Bank',
  'Jammu & Kashmir Bank',
  'Ujjivan Small Finance Bank',
  'Equitas Small Finance Bank',
  'Dhanlaxmi Bank',
  'CSB Bank',
  'DCB Bank',
  'Nainital Bank',
  'Baroda UP Bank (Gramin)',
  'Aryavart Bank (Gramin)',
  'Prathama UP Gramin Bank',
  'Other Indian Bank / ग्रामीण बैंक',
];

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
  Map<String, dynamic>? _savedBank;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.fetchWallet(),
        widget.api.fetchBankAccount().catchError((_) => null),
      ]);
      final data = results[0] as Map<String, dynamic>;
      final bank = results[1];
      final sum = (data['summary'] as Map?) ?? {};
      if (!mounted) return;
      setState(() {
        _balance = (data['balance'] as num?)?.toDouble() ?? 0;
        _earnings = (sum['totalEarnings'] as num?)?.toDouble() ?? 0;
        _ledger = (data['ledger'] as List<LedgerEntry>?) ?? [];
        _savedBank = bank;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBankEditor(AppStrings s) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BankDetailsSheet(api: widget.api, initial: _savedBank),
    );
    if (saved == true) _load();
  }

  Future<void> _withdraw(AppStrings s) async {
    final defaultUpi = (_savedBank?['upiId'] ?? '').toString().trim();
    final amtCtrl = TextEditingController(text: _balance > 0 ? _balance.toStringAsFixed(0) : '');
    final upiCtrl = TextEditingController(text: defaultUpi);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFFF3F8FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(s.isHi ? 'UPI निकासी अनुरोध' : 'UPI Payout Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'राशि (₹)', prefixIcon: Icon(Icons.currency_rupee_rounded)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: upiCtrl,
              decoration: const InputDecoration(labelText: 'आपका UPI ID', hintText: 'name@ybl', prefixIcon: Icon(Icons.qr_code_rounded)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('रद्द')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF006BD6), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('अनुरोध भेजें'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (upiCtrl.text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('कृपया सही UPI ID दर्ज करें।')));
      return;
    }
    try {
      final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
      await widget.api.requestPayout(amt, upiCtrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('निकासी अनुरोध भेजा गया! ✅'), backgroundColor: Color(0xFF006BD6)),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Widget _buildQrThumb(String? dataUri, {double size = 64}) {
    if (dataUri == null || dataUri.isEmpty) return const SizedBox.shrink();
    try {
      final b64 = dataUri.contains(',') ? dataUri.split(',').last : dataUri;
      final bytes = base64Decode(b64);
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover),
      );
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.api.language);
    final bankName = (_savedBank?['bankName'] ?? '').toString().trim();
    final holder = (_savedBank?['accountHolder'] ?? '').toString().trim();
    final accNo = (_savedBank?['accountNumber'] ?? '').toString().trim();
    final ifsc = (_savedBank?['ifscCode'] ?? '').toString().trim();
    final upiId = (_savedBank?['upiId'] ?? '').toString().trim();
    final qrImg = _savedBank?['qrImage']?.toString();
    final hasBank = bankName.isNotEmpty || upiId.isNotEmpty || (qrImg != null && qrImg.isNotEmpty);

    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 86),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaTopBar(
                  eyebrow: s.isHi ? '01  /  भुगतान' : '01  /  Payments',
                  trailing: IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: AppTheme.textDark),
                    onPressed: _load,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.isHi ? 'कमाई और भुगतान' : 'Earnings & Payments',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.textDark),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF006BD6)))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            children: [
                              // Hero Balance Card
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color(0xFF042B5E), Color(0xFF006BD6), Color(0xFF00A8E8)],
                                  ),
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF006BD6).withValues(alpha: 0.28),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.isHi ? 'उपलब्ध बैलेंस' : 'Available Balance',
                                      style: const TextStyle(color: AppTheme.heroSubtext, fontSize: 13),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '₹${_balance.toStringAsFixed(2)}',
                                      style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${s.isHi ? "कुल कमाई" : "Total Earnings"}: ₹${_earnings.toStringAsFixed(2)}',
                                      style: const TextStyle(color: AppTheme.lime, fontSize: 12.5, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 16),
                                    FigmaPrimaryButton(
                                      label: s.isHi ? 'UPI निकासी अनुरोध' : 'Request UPI Payout',
                                      backgroundColor: Colors.white,
                                      foregroundColor: const Color(0xFF042B5E),
                                      onPressed: _balance > 0 ? () => _withdraw(s) : null,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Customer's Own Bank Account, UPI ID & QR Code Card!
                              LiquidGlassCard(
                                radius: 22,
                                opacity: 0.82,
                                padding: const EdgeInsets.all(16),
                                borderColor: const Color(0xFF006BD6).withValues(alpha: 0.30),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(colors: [Color(0xFF005BEA), Color(0xFF00B4FF)]),
                                            borderRadius: BorderRadius.circular(13),
                                          ),
                                          child: const Icon(Icons.account_balance_rounded, color: Colors.white, size: 22),
                                        ),
                                        const SizedBox(width: 11),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s.isHi ? 'मेरा बैंक अकाउंट और UPI / QR' : 'My Bank, UPI & QR Code',
                                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                              ),
                                              Text(
                                                s.isHi ? 'किराया सीधे आपके खाते/QR में जाएगा' : 'Receive payments directly',
                                                style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (hasBank)
                                          const FigmaPill(
                                            label: 'सेट है ✓',
                                            background: Color(0xFFD8F5E3),
                                            foreground: Color(0xFF0C6B37),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (hasBank)
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.72),
                                          borderRadius: BorderRadius.circular(15),
                                          border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  if (bankName.isNotEmpty)
                                                    Text(bankName, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                                                  if (holder.isNotEmpty)
                                                    Text(holder, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                                  if (accNo.isNotEmpty)
                                                    Text(
                                                      'A/C: ${accNo.length > 4 ? "••••${accNo.substring(accNo.length - 4)}" : accNo}${ifsc.isNotEmpty ? " · $ifsc" : ""}',
                                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF042B5E)),
                                                    ),
                                                  if (upiId.isNotEmpty)
                                                    Padding(
                                                      padding: const EdgeInsets.only(top: 4),
                                                      child: Row(
                                                        children: [
                                                          const Icon(Icons.qr_code_rounded, size: 15, color: Color(0xFF006BD6)),
                                                          const SizedBox(width: 5),
                                                          Expanded(
                                                            child: Text(
                                                              upiId,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF006BD6)),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            if (qrImg != null && qrImg.isNotEmpty) ...[
                                              const SizedBox(width: 10),
                                              Container(
                                                padding: const EdgeInsets.all(3),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius: BorderRadius.circular(14),
                                                  border: Border.all(color: const Color(0xFF006BD6).withValues(alpha: 0.25)),
                                                ),
                                                child: _buildQrThumb(qrImg, size: 62),
                                              ),
                                            ],
                                          ],
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF4E5).withValues(alpha: 0.85),
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFFE67E00)),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'अपना बैंक खाता, UPI ID या PhonePe/GPay/Paytm का QR कोड जोड़ें ताकि यात्री सीधे आपको पेमेंट कर सकें।',
                                                style: TextStyle(fontSize: 12, color: Color(0xFF7A4500), height: 1.35),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                    FigmaPrimaryButton(
                                      label: hasBank
                                          ? (s.isHi ? 'बैंक / UPI / QR बदलें' : 'Update Bank / UPI / QR')
                                          : (s.isHi ? 'बैंक डिटेल्स / UPI / QR जोड़ें' : 'Add Bank / UPI / QR'),
                                      backgroundColor: const Color(0xFF006BD6),
                                      foregroundColor: Colors.white,
                                      onPressed: () => _openBankEditor(s),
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
                                const LiquidGlassCard(
                                  opacity: 0.68,
                                  child: Row(
                                    children: [
                                      Icon(Icons.receipt_long_outlined, color: Color(0xFF006BD6)),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'अभी कोई लेन-देन नहीं हुआ है।',
                                          style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                ..._ledger.map((e) => Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: LiquidGlassCard(
                                        radius: 18,
                                        opacity: 0.80,
                                        padding: const EdgeInsets.all(14),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: (e.entryType == 'credit' ? AppTheme.emerald : const Color(0xFFFF7A00))
                                                    .withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Icon(
                                                e.entryType == 'credit' ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                                                size: 19,
                                                color: e.entryType == 'credit' ? AppTheme.emerald : const Color(0xFFE65100),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(e.description, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textDark)),
                                                  Text('बैलेंस: ₹${e.balanceAfter.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              '${e.entryType == "credit" ? "+" : "-"}₹${e.amount.toStringAsFixed(0)}',
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w900,
                                                color: e.entryType == 'credit' ? AppTheme.emerald : AppTheme.danger,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Liquid Glass Bottom Sheet for adding/editing own Bank Account, ALL Indian banks picker, IFSC check, UPI ID & own QR Photo.
class _BankDetailsSheet extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic>? initial;

  const _BankDetailsSheet({required this.api, this.initial});

  @override
  State<_BankDetailsSheet> createState() => _BankDetailsSheetState();
}

class _BankDetailsSheetState extends State<_BankDetailsSheet> {
  final _picker = ImagePicker();
  String _selectedBank = kIndianBanks.first;
  late final TextEditingController _holderCtrl;
  late final TextEditingController _accCtrl;
  late final TextEditingController _ifscCtrl;
  late final TextEditingController _upiCtrl;
  String? _qrDataUri;
  bool _qrChanged = false;
  bool _checkingIfsc = false;
  IfscDetails? _ifscInfo;
  String? _ifscErr;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final existingBank = (init?['bankName'] ?? '').toString().trim();
    if (existingBank.isNotEmpty) {
      _selectedBank = kIndianBanks.contains(existingBank) ? existingBank : kIndianBanks.last;
    }
    _holderCtrl = TextEditingController(text: (init?['accountHolder'] ?? widget.api.user?.name ?? '').toString());
    _accCtrl = TextEditingController(text: (init?['accountNumber'] ?? '').toString());
    _ifscCtrl = TextEditingController(text: (init?['ifscCode'] ?? '').toString());
    _upiCtrl = TextEditingController(text: (init?['upiId'] ?? '').toString());
    _qrDataUri = init?['qrImage']?.toString();
  }

  @override
  void dispose() {
    _holderCtrl.dispose();
    _accCtrl.dispose();
    _ifscCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickBank() async {
    final searchCtrl = TextEditingController();
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setB) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? kIndianBanks
              : kIndianBanks.where((b) => b.toLowerCase().contains(q)).toList();
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.72,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFEAF5FF), Color(0xFFF7FBFF), Color(0xFFFFF5E8)],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              children: [
                Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 12),
                const Text('अपना बैंक चुनें', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppTheme.textDark)),
                const SizedBox(height: 10),
                TextField(
                  controller: searchCtrl,
                  onChanged: (_) => setB(() {}),
                  decoration: InputDecoration(
                    hintText: 'बैंक का नाम खोजें (SBI, HDFC, PNB...)',
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF006BD6)),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.cardBorder),
                    itemBuilder: (_, i) {
                      final bank = filtered[i];
                      final active = bank == _selectedBank;
                      return ListTile(
                        leading: Icon(
                          Icons.account_balance_rounded,
                          color: active ? const Color(0xFF006BD6) : AppTheme.textMuted,
                        ),
                        title: Text(
                          bank,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                            color: active ? const Color(0xFF006BD6) : AppTheme.textDark,
                          ),
                        ),
                        trailing: active ? const Icon(Icons.check_circle_rounded, color: Color(0xFF006BD6)) : null,
                        onTap: () => Navigator.pop(ctx, bank),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (chosen != null) setState(() => _selectedBank = chosen);
  }

  Future<void> _verifyIfsc() async {
    final code = _ifscCtrl.text.trim().toUpperCase();
    if (!IndiaApisService.isValidIfsc(code)) {
      setState(() {
        _ifscInfo = null;
        _ifscErr = 'सही 11-अंकों का IFSC डालें (जैसे: SBIN0000125)';
      });
      return;
    }
    setState(() {
      _checkingIfsc = true;
      _ifscErr = null;
    });
    final res = await IndiaApisService.lookupIfsc(widget.api, code);
    if (!mounted) return;
    setState(() {
      _checkingIfsc = false;
      _ifscInfo = res;
      if (res == null) {
        _ifscErr = 'यह IFSC कोड नहीं मिला। कृपया जाँच लें।';
      } else {
        final match = kIndianBanks.where((b) =>
            b.toLowerCase().contains(res.bankName.toLowerCase().split(' ').first)).toList();
        if (match.isNotEmpty) _selectedBank = match.first;
      }
    });
  }

  Future<void> _pickQr(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 78,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 2.2 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('कृपया छोटी फ़ोटो चुनें (2 MB से कम)।')));
        return;
      }
      final uri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      setState(() {
        _qrDataUri = uri;
        _qrChanged = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QR फ़ोटो नहीं चुनी जा सकी: $e')));
    }
  }

  Future<void> _save() async {
    final acc = _accCtrl.text.trim();
    final upi = _upiCtrl.text.trim();
    if (acc.isEmpty && upi.isEmpty && (_qrDataUri == null || _qrDataUri!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('कृपया बैंक अकाउंट नंबर, UPI ID या अपना QR कोड ज़रूर जोड़ें।')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.api.saveBankAccount(
        bankName: _selectedBank,
        accountHolder: _holderCtrl.text.trim(),
        accountNumber: acc,
        ifscCode: _ifscCtrl.text.trim().toUpperCase(),
        upiId: upi,
        qrImage: _qrDataUri,
        includeQr: _qrChanged,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('बैंक, UPI और QR जानकारी सुरक्षित सहेजी गई! ✅'), backgroundColor: Color(0xFF006BD6)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppTheme.danger),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget? qrPreview;
    if (_qrDataUri != null && _qrDataUri!.isNotEmpty) {
      try {
        final b64 = _qrDataUri!.contains(',') ? _qrDataUri!.split(',').last : _qrDataUri!;
        qrPreview = ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(base64Decode(b64), width: 120, height: 120, fit: BoxFit.cover),
        );
      } catch (_) {}
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE6F4FF), Color(0xFFF6FAFF), Color(0xFFFFF5E8)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(width: 44, height: 4, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
              ),
              const SizedBox(height: 12),
              const Text(
                'बैंक अकाउंट, UPI और QR जोड़ें',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.textDark),
              ),
              const SizedBox(height: 3),
              const Text(
                'आपके ग्राहक सीधे इसी बैंक / UPI ID / QR कोड पर पेमेंट करेंगे।',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),

              // Select Bank from ALL Indian Banks
              LiquidGlassCard(
                radius: 16,
                opacity: 0.88,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: _pickBank,
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_rounded, color: Color(0xFF006BD6), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('बैंक चुनें (सभी भारतीय बैंक)', style: TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                          Text(_selectedBank, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textDark)),
                        ],
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF006BD6)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _holderCtrl,
                decoration: const InputDecoration(
                  labelText: 'खाताधारक का नाम (Account Holder)',
                  prefixIcon: Icon(Icons.person_outline_rounded, color: Color(0xFF006BD6)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _accCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'बैंक अकाउंट नंबर (Account Number)',
                  prefixIcon: Icon(Icons.numbers_rounded, color: Color(0xFF006BD6)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ifscCtrl,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 11,
                      decoration: const InputDecoration(
                        labelText: 'IFSC कोड',
                        hintText: 'SBIN0000125',
                        counterText: '',
                        prefixIcon: Icon(Icons.verified_outlined, color: Color(0xFF006BD6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _checkingIfsc ? null : _verifyIfsc,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF006BD6),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    child: _checkingIfsc
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('जाँचें', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              if (_ifscErr != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_ifscErr!, style: const TextStyle(color: AppTheme.danger, fontSize: 12)),
                ),
              if (_ifscInfo != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFD8F5E3), borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      '✓ ${_ifscInfo!.bankName} · ${_ifscInfo!.branch}, ${_ifscInfo!.city}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0C6B37)),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _upiCtrl,
                decoration: const InputDecoration(
                  labelText: 'अपना UPI ID (PhonePe / GPay / Paytm)',
                  hintText: '9876543210@ybl',
                  prefixIcon: Icon(Icons.qr_code_rounded, color: Color(0xFFFF7A00)),
                ),
              ),
              const SizedBox(height: 14),

              // Own QR Code Upload Section
              LiquidGlassCard(
                radius: 18,
                opacity: 0.85,
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF006BD6)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'अपना पेमेंट QR कोड फ़ोटो अपलोड करें',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (qrPreview != null) ...[
                      qrPreview,
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _qrDataUri = null;
                          _qrChanged = true;
                        }),
                        icon: const Icon(Icons.delete_outline_rounded, size: 17, color: AppTheme.danger),
                        label: const Text('QR हटाएँ', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700)),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickQr(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_rounded, size: 18, color: Color(0xFF006BD6)),
                            label: const Text('गैलरी से चुनें', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickQr(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Color(0xFFFF7A00)),
                            label: const Text('कैमरा से लें', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FigmaPrimaryButton(
                label: 'बैंक / UPI / QR सहेजें',
                backgroundColor: const Color(0xFF006BD6),
                foregroundColor: Colors.white,
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
