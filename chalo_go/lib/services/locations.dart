class PresetLocation {
  final String name;
  final String district;
  final double lat;
  final double lng;

  const PresetLocation({
    required this.name,
    required this.district,
    required this.lat,
    required this.lng,
  });
}

/// Pilot corridor stops matching blueprint Section 1 & 14 (Lucknow–Barabanki & Unnao–Kanpur)
const List<PresetLocation> kPilotLocations = [
  PresetLocation(name: 'लखनऊ (चारबाग)', district: 'Lucknow', lat: 26.8318, lng: 80.9191),
  PresetLocation(name: 'चिनहट तिराहा', district: 'Lucknow', lat: 26.8780, lng: 81.0315),
  PresetLocation(name: 'सफेदाबाद', district: 'Barabanki', lat: 26.9061, lng: 81.1230),
  PresetLocation(name: 'बाराबंकी (स्टेशन रोड)', district: 'Barabanki', lat: 26.9277, lng: 81.1835),
  PresetLocation(name: 'लखनऊ (आलमबाग)', district: 'Lucknow', lat: 26.8130, lng: 80.8965),
  PresetLocation(name: 'बंथरा', district: 'Lucknow', lat: 26.7052, lng: 80.8300),
  PresetLocation(name: 'उन्नाव बाईपास', district: 'Unnao', lat: 26.5393, lng: 80.4878),
  PresetLocation(name: 'कानपुर (सेंट्रल)', district: 'Kanpur', lat: 26.4499, lng: 80.3319),
];
