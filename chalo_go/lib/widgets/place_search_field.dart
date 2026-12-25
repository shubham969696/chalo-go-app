import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../services/api_service.dart';
import '../services/india_apis_service.dart';
import '../services/places_service.dart';
import '../theme/app_theme.dart';
import 'figma_widgets.dart';

/// Google Maps–style searchable location input matching ChaloGo Figma design.
/// Tapping opens a full-screen autocomplete search sheet with instant GPS auto-detect.
class PlaceSearchField extends StatelessWidget {
  final ApiService api;
  final String label;
  final String placeholder;
  final IconData icon;
  final SelectedPlace? value;
  final bool loadingGps;
  final bool showGpsButton;
  final double? biasLat;
  final double? biasLng;
  final ValueChanged<SelectedPlace> onSelected;
  final VoidCallback? onDetectGps;

  const PlaceSearchField({
    super.key,
    required this.api,
    required this.label,
    required this.placeholder,
    required this.icon,
    required this.value,
    this.loadingGps = false,
    this.showGpsButton = false,
    this.biasLat,
    this.biasLng,
    required this.onSelected,
    this.onDetectGps,
  });

  Future<void> _openPicker(BuildContext context) async {
    final picked = await Navigator.push<SelectedPlace>(
      context,
      MaterialPageRoute(
        builder: (_) => _PlaceSearchSheet(
          api: api,
          title: label,
          placeholder: placeholder,
          biasLat: biasLat,
          biasLng: biasLng,
        ),
      ),
    );
    if (picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      radius: 16,
      opacity: 0.78,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      borderColor: value != null
          ? const Color(0xFF006BD6).withValues(alpha: 0.40)
          : Colors.white.withValues(alpha: 0.85),
      onTap: () => _openPicker(context),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (value != null ? const Color(0xFF006BD6) : AppTheme.textMuted)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 19,
              color: value != null ? const Color(0xFF006BD6) : AppTheme.textMuted,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 2),
                if (loadingGps)
                  const Text(
                    'वर्तमान लोकेशन ढूँढी जा रही है...',
                    style: TextStyle(fontSize: 13, color: Color(0xFF006BD6), fontWeight: FontWeight.w700),
                  )
                else if (value != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                      ),
                      if (value!.address != value!.name)
                        Text(
                          value!.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                        ),
                    ],
                  )
                else
                  Text(
                    placeholder,
                    style: TextStyle(fontSize: 13.5, color: AppTheme.textMuted.withValues(alpha: 0.8)),
                  ),
              ],
            ),
          ),
          if (showGpsButton && onDetectGps != null)
            loadingGps
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF006BD6)),
                  )
                : IconButton(
                    tooltip: 'मेरी वर्तमान लोकेशन',
                    icon: const Icon(Icons.my_location_rounded, size: 19, color: Color(0xFF006BD6)),
                    visualDensity: VisualDensity.compact,
                    onPressed: onDetectGps,
                  )
          else
            const Icon(Icons.search_rounded, size: 19, color: Color(0xFF006BD6)),
        ],
      ),
    );
  }
}

class _PlaceSearchSheet extends StatefulWidget {
  final ApiService api;
  final String title;
  final String placeholder;
  final double? biasLat;
  final double? biasLng;

  const _PlaceSearchSheet({
    required this.api,
    required this.title,
    required this.placeholder,
    this.biasLat,
    this.biasLng,
  });

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<PlaceSuggestion> _results = [];
  List<PinOffice> _pinOffices = [];
  bool _searching = false;
  bool _detecting = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _results = [];
        _pinOffices = [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final trimmed = q.trim();
      if (IndiaApisService.isValidPincode(trimmed)) {
        final pinRes = await IndiaApisService.lookupPincode(widget.api, trimmed);
        if (!mounted) return;
        if (pinRes != null && pinRes.offices.isNotEmpty) {
          setState(() {
            _pinOffices = pinRes.offices;
            _results = [];
            _searching = false;
          });
          return;
        }
      }
      final list = await PlacesService.searchPlaces(
        widget.api,
        q,
        biasLat: widget.biasLat,
        biasLng: widget.biasLng,
      );
      if (mounted) {
        setState(() {
          _pinOffices = [];
          _results = list;
          _searching = false;
        });
      }
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion s) async {
    setState(() => _searching = true);
    final place = await PlacesService.resolveSuggestion(widget.api, s);
    if (!mounted) return;
    setState(() => _searching = false);
    if (place != null) {
      Navigator.pop(context, place);
    } else {
      setState(() => _error = 'इस स्थान के निर्देशांक नहीं मिल सके। कृपया दूसरा नाम चुनें।');
    }
  }

  Future<void> _selectPinOffice(PinOffice office) async {
    setState(() {
      _searching = true;
      _error = null;
    });
    // Resolve coordinates using free Nominatim/Places search (office name -> district fallback)
    final queries = [
      '${office.name}, ${office.district}, ${office.state}',
      '${office.district}, ${office.state}, ${office.pincode}',
    ];
    for (final q in queries) {
      final matches = await PlacesService.searchPlaces(
        widget.api,
        q,
        biasLat: widget.biasLat,
        biasLng: widget.biasLng,
      );
      if (matches.isNotEmpty) {
        final place = await PlacesService.resolveSuggestion(widget.api, matches.first);
        if (place != null && mounted) {
          setState(() => _searching = false);
          Navigator.pop(
            context,
            SelectedPlace(
              name: '${office.name} (${office.pincode})',
              address: '${office.name}, ${office.district}, ${office.state} - ${office.pincode}',
              lat: place.lat,
              lng: place.lng,
            ),
          );
          return;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _searching = false;
      _error = 'इस पिनकोड क्षेत्र का मैप पॉइंट नहीं मिला। कृपया इलाके का नाम लिखकर चुनें।';
    });
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _detecting = true;
      _error = null;
    });
    final place = await PlacesService.detectCurrentPlace(widget.api);
    if (!mounted) return;
    setState(() => _detecting = false);
    if (place != null) {
      Navigator.pop(context, place);
    } else {
      setState(() => _error = 'GPS लोकेशन नहीं मिल सकी। कृपया फ़ोन में Location चालू करें।');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FigmaTopBar(
                eyebrow: widget.title,
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _ctrl,
                autofocus: true,
                onChanged: _onQueryChanged,
                decoration: InputDecoration(
                  hintText: widget.placeholder,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.88),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: const Color(0xFF006BD6).withValues(alpha: 0.25)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFF006BD6), width: 1.5),
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF006BD6)),
                  suffixIcon: _ctrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _ctrl.clear();
                            _onQueryChanged('');
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              // Instant GPS Auto-Detect button (Liquid Glass Blue)
              LiquidGlassCard(
                radius: 16,
                opacity: 0.82,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                borderColor: const Color(0xFF006BD6).withValues(alpha: 0.30),
                onTap: _detecting ? null : _useCurrentLocation,
                child: Row(
                  children: [
                    _detecting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF006BD6)),
                          )
                        : const Icon(Icons.my_location_rounded, color: Color(0xFF006BD6), size: 20),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'मेरी वर्तमान लोकेशन उपयोग करें (Auto GPS)',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF042B5E)),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF006BD6)),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 12.5)),
                ),
              const SizedBox(height: 12),
              if (_searching)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(color: AppTheme.primaryGreen),
                  ),
                )
              else
                Expanded(
                  child: _pinOffices.isNotEmpty
                      ? ListView.separated(
                          itemCount: _pinOffices.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.cardBorder),
                          itemBuilder: (_, i) {
                            final o = _pinOffices[i];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              leading: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF9800).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: const Icon(Icons.markunread_mailbox_outlined, color: Color(0xFFE67E00), size: 19),
                              ),
                              title: Text(
                                '${o.name} (${o.pincode})',
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                              ),
                              subtitle: Text(
                                '${o.district}, ${o.state} · ${o.branchType}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF006BD6)),
                              onTap: () => _selectPinOffice(o),
                            );
                          },
                        )
                      : _results.isEmpty
                          ? Center(
                              child: Text(
                                _ctrl.text.trim().length < 2
                                    ? 'किसी भी शहर, गाँव, सड़क, स्टेशन या 6-अंक PIN कोड से खोजें।'
                                    : 'कोई स्थान नहीं मिला। अलग नाम या 6-अंक PIN कोड से खोजें।',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                              ),
                            )
                          : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.cardBorder),
                          itemBuilder: (_, i) {
                            final item = _results[i];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                leading: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Icon(Icons.location_on_outlined, color: Color(0xFF006BD6), size: 19),
                                ),
                                title: Text(
                                  item.name,
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppTheme.textDark),
                                ),
                                subtitle: Text(
                                  item.address,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                ),
                                trailing: item.distanceKm != null
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF006BD6).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '${item.distanceKm!.toStringAsFixed(item.distanceKm! >= 10 ? 0 : 1)} km',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF042B5E),
                                          ),
                                        ),
                                      )
                                    : null,
                              onTap: () => _selectSuggestion(item),
                            );
                          },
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
