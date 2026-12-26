import 'package:material_ui/material_ui.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Clean first screen letting user pick Hindi or English with a bold Continue bar.
class LanguageSelectionScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onContinue;

  const LanguageSelectionScreen({
    super.key,
    required this.api,
    required this.onContinue,
  });

  @override
  State<LanguageSelectionScreen> createState() => _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.api.language == 'en' ? 'en' : 'hi';
  }

  @override
  Widget build(BuildContext context) {
    final isHi = _selected == 'hi';
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFCFEAFF), Color(0xFFF4F9FF), Color(0xFFE4F2FF)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 18),
                Container(
                  width: 96,
                  height: 96,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0052CC).withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/chalogo_logo.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(Icons.directions_car_filled_rounded, size: 48, color: Color(0xFF0052CC)),
                  ),
                ),
                const SizedBox(height: 18),
                RichText(
                  text: const TextSpan(
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -0.5),
                    children: [
                      TextSpan(text: 'Chalo', style: TextStyle(color: Color(0xFF0047B3))),
                      TextSpan(text: 'Go', style: TextStyle(color: Color(0xFFFF6B00))),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Ride Bhi... Delivery Bhi...',
                  style: TextStyle(fontSize: 13.5, fontStyle: FontStyle.italic, fontWeight: FontWeight.w700, color: Color(0xFF0B254B)),
                ),
                const SizedBox(height: 36),
                Text(
                  isHi ? 'अपनी भाषा चुनें' : 'Choose your language',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0B254B)),
                ),
                const SizedBox(height: 6),
                Text(
                  isHi ? 'आप इसे बाद में Settings से भी बदल सकते हैं' : 'You can change this anytime in Settings',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 22),
                _LangTile(
                  selected: _selected == 'hi',
                  badge: 'अ',
                  title: 'हिंदी (Hindi)',
                  subtitle: 'अपनी भाषा में आसान अनुभव',
                  onTap: () => setState(() => _selected = 'hi'),
                ),
                const SizedBox(height: 12),
                _LangTile(
                  selected: _selected == 'en',
                  badge: 'A',
                  title: 'English',
                  subtitle: 'Continue in English',
                  onTap: () => setState(() => _selected = 'en'),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(colors: [Color(0xFF0047D1), Color(0xFF007BFF)]),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0052CC).withValues(alpha: 0.32),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () async {
                        await widget.api.setLanguage(_selected);
                        widget.onContinue();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      child: Text(
                        isHi ? 'आगे बढ़ें (Continue) →' : 'Continue →',
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                      ),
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

class _LangTile extends StatelessWidget {
  final bool selected;
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LangTile({
    required this.selected,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? const Color(0xFF0052CC) : const Color(0xFFD6E6FA),
            width: selected ? 2.2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0052CC).withValues(alpha: selected ? 0.14 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: selected ? const Color(0xFF0052CC) : const Color(0xFFEAF3FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: selected ? Colors.white : const Color(0xFF0052CC),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: Color(0xFF0B254B))),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
              color: selected ? const Color(0xFF0052CC) : Colors.black26,
              size: 26,
            ),
          ],
        ),
      ),
    );
  }
}
