/// Coordinates and lookup tables for the Fake GPS (mock location) feature.
///
/// The app knows the VPN exit only as a country code, a city name and a
/// Cloudflare colo code (see GeoEndpoint); it has no latitude/longitude.
/// This file maps those to a representative point (usually the colo city)
/// so the phone's mock location can match the VPN exit location.
class FakeGpsCoords {
  const FakeGpsCoords(this.latitude, this.longitude, {this.label = ''});

  final double latitude;
  final double longitude;

  /// Human-readable place name, e.g. "Frankfurt, DE". May be empty for
  /// coordinates the user typed by hand.
  final String label;

  bool get isValid =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  @override
  bool operator ==(Object other) =>
      other is FakeGpsCoords &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
}

/// Parses one coordinate typed by the user.
///
/// Accepts a dot or comma decimal separator and Persian/Arabic digits, so
/// "۵۰٫۱۱۰۹" and "50,1109" both work. Returns null when the text is not a
/// number or falls outside [min]..[max].
double? parseCoordinate(
  String raw, {
  required double min,
  required double max,
}) {
  var text = raw.trim();
  if (text.isEmpty) return null;
  const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final persian = persianDigits.indexOf(char);
    final arabic = arabicDigits.indexOf(char);
    if (persian >= 0) {
      buffer.write(persian);
    } else if (arabic >= 0) {
      buffer.write(arabic);
    } else if (char == '٫' || char == ',') {
      buffer.write('.');
    } else if (char == '−' || char == '–') {
      buffer.write('-');
    } else {
      buffer.write(char);
    }
  }
  text = buffer.toString().replaceAll(' ', '');
  final value = double.tryParse(text);
  if (value == null || value.isNaN || value.isInfinite) return null;
  if (value < min || value > max) return null;
  return value;
}

/// Parses a latitude/longitude pair; null when either side is invalid.
FakeGpsCoords? parseFakeGpsCoords(String latitude, String longitude) {
  final lat = parseCoordinate(latitude, min: -90, max: 90);
  final lng = parseCoordinate(longitude, min: -180, max: 180);
  if (lat == null || lng == null) return null;
  return FakeGpsCoords(lat, lng);
}

/// Representative coordinates per exit country (ISO 3166-1 alpha-2),
/// covering the countries WARP exits commonly land in.
const Map<String, FakeGpsCoords> fakeGpsCountryCoords = <String, FakeGpsCoords>{
  'DE': FakeGpsCoords(50.1109, 8.6821, label: 'Frankfurt, DE'),
  'NL': FakeGpsCoords(52.3676, 4.9041, label: 'Amsterdam, NL'),
  'FR': FakeGpsCoords(48.8566, 2.3522, label: 'Paris, FR'),
  'GB': FakeGpsCoords(51.5074, -0.1278, label: 'London, GB'),
  'US': FakeGpsCoords(40.7128, -74.0060, label: 'New York, US'),
  'AE': FakeGpsCoords(25.2048, 55.2708, label: 'Dubai, AE'),
  'TR': FakeGpsCoords(41.0082, 28.9784, label: 'Istanbul, TR'),
  'FI': FakeGpsCoords(60.1699, 24.9384, label: 'Helsinki, FI'),
  'SE': FakeGpsCoords(59.3293, 18.0686, label: 'Stockholm, SE'),
  'PL': FakeGpsCoords(52.2297, 21.0122, label: 'Warsaw, PL'),
  'AT': FakeGpsCoords(48.2082, 16.3738, label: 'Vienna, AT'),
  'CH': FakeGpsCoords(47.3769, 8.5417, label: 'Zurich, CH'),
  'ES': FakeGpsCoords(40.4168, -3.7038, label: 'Madrid, ES'),
  'IT': FakeGpsCoords(45.4642, 9.1900, label: 'Milan, IT'),
  'JP': FakeGpsCoords(35.6762, 139.6503, label: 'Tokyo, JP'),
  'SG': FakeGpsCoords(1.3521, 103.8198, label: 'Singapore, SG'),
  'CA': FakeGpsCoords(43.6532, -79.3832, label: 'Toronto, CA'),
  'AU': FakeGpsCoords(-33.8688, 151.2093, label: 'Sydney, AU'),
  'IR': FakeGpsCoords(35.6892, 51.3890, label: 'Tehran, IR'),
  'IE': FakeGpsCoords(53.3498, -6.2603, label: 'Dublin, IE'),
  'BE': FakeGpsCoords(50.8503, 4.3517, label: 'Brussels, BE'),
  'DK': FakeGpsCoords(55.6761, 12.5683, label: 'Copenhagen, DK'),
  'NO': FakeGpsCoords(59.9139, 10.7522, label: 'Oslo, NO'),
  'PT': FakeGpsCoords(38.7223, -9.1393, label: 'Lisbon, PT'),
  'CZ': FakeGpsCoords(50.0755, 14.4378, label: 'Prague, CZ'),
  'HU': FakeGpsCoords(47.4979, 19.0402, label: 'Budapest, HU'),
  'RO': FakeGpsCoords(44.4268, 26.1025, label: 'Bucharest, RO'),
  'GR': FakeGpsCoords(37.9838, 23.7275, label: 'Athens, GR'),
  'IN': FakeGpsCoords(19.0760, 72.8777, label: 'Mumbai, IN'),
  'KR': FakeGpsCoords(37.5665, 126.9780, label: 'Seoul, KR'),
  'HK': FakeGpsCoords(22.3193, 114.1694, label: 'Hong Kong, HK'),
  'BR': FakeGpsCoords(-23.5505, -46.6333, label: 'Sao Paulo, BR'),
  'ZA': FakeGpsCoords(-26.2041, 28.0473, label: 'Johannesburg, ZA'),
};

/// Coordinates per Cloudflare colo (IATA) code, for the colos WARP users
/// in the region most often exit through. The colo is more precise than
/// the country, so it wins when present.
const Map<String, FakeGpsCoords> fakeGpsColoCoords = <String, FakeGpsCoords>{
  'FRA': FakeGpsCoords(50.1109, 8.6821, label: 'Frankfurt, DE'),
  'AMS': FakeGpsCoords(52.3676, 4.9041, label: 'Amsterdam, NL'),
  'CDG': FakeGpsCoords(48.8566, 2.3522, label: 'Paris, FR'),
  'LHR': FakeGpsCoords(51.5074, -0.1278, label: 'London, GB'),
  'DXB': FakeGpsCoords(25.2048, 55.2708, label: 'Dubai, AE'),
  'IST': FakeGpsCoords(41.0082, 28.9784, label: 'Istanbul, TR'),
  'HEL': FakeGpsCoords(60.1699, 24.9384, label: 'Helsinki, FI'),
  'ARN': FakeGpsCoords(59.3293, 18.0686, label: 'Stockholm, SE'),
  'WAW': FakeGpsCoords(52.2297, 21.0122, label: 'Warsaw, PL'),
  'VIE': FakeGpsCoords(48.2082, 16.3738, label: 'Vienna, AT'),
  'ZRH': FakeGpsCoords(47.3769, 8.5417, label: 'Zurich, CH'),
  'MAD': FakeGpsCoords(40.4168, -3.7038, label: 'Madrid, ES'),
  'MXP': FakeGpsCoords(45.4642, 9.1900, label: 'Milan, IT'),
  'NRT': FakeGpsCoords(35.6762, 139.6503, label: 'Tokyo, JP'),
  'SIN': FakeGpsCoords(1.3521, 103.8198, label: 'Singapore, SG'),
  'YYZ': FakeGpsCoords(43.6532, -79.3832, label: 'Toronto, CA'),
  'SYD': FakeGpsCoords(-33.8688, 151.2093, label: 'Sydney, AU'),
  'IAD': FakeGpsCoords(38.9531, -77.4475, label: 'Ashburn, US'),
  'EWR': FakeGpsCoords(40.7128, -74.0060, label: 'New York, US'),
  'ORD': FakeGpsCoords(41.8781, -87.6298, label: 'Chicago, US'),
  'DFW': FakeGpsCoords(32.7767, -96.7970, label: 'Dallas, US'),
  'LAX': FakeGpsCoords(34.0522, -118.2437, label: 'Los Angeles, US'),
  'SJC': FakeGpsCoords(37.3387, -121.8853, label: 'San Jose, US'),
  'MIA': FakeGpsCoords(25.7617, -80.1918, label: 'Miami, US'),
  'DUB': FakeGpsCoords(53.3498, -6.2603, label: 'Dublin, IE'),
  'BRU': FakeGpsCoords(50.8503, 4.3517, label: 'Brussels, BE'),
  'CPH': FakeGpsCoords(55.6761, 12.5683, label: 'Copenhagen, DK'),
  'OSL': FakeGpsCoords(59.9139, 10.7522, label: 'Oslo, NO'),
  'LIS': FakeGpsCoords(38.7223, -9.1393, label: 'Lisbon, PT'),
  'PRG': FakeGpsCoords(50.0755, 14.4378, label: 'Prague, CZ'),
  'BUD': FakeGpsCoords(47.4979, 19.0402, label: 'Budapest, HU'),
  'OTP': FakeGpsCoords(44.4268, 26.1025, label: 'Bucharest, RO'),
  'ATH': FakeGpsCoords(37.9838, 23.7275, label: 'Athens, GR'),
  'BOM': FakeGpsCoords(19.0760, 72.8777, label: 'Mumbai, IN'),
  'ICN': FakeGpsCoords(37.5665, 126.9780, label: 'Seoul, KR'),
  'HKG': FakeGpsCoords(22.3193, 114.1694, label: 'Hong Kong, HK'),
  'GRU': FakeGpsCoords(-23.5505, -46.6333, label: 'Sao Paulo, BR'),
  'JNB': FakeGpsCoords(-26.2041, 28.0473, label: 'Johannesburg, ZA'),
};

/// City names (as returned by the geo lookup) mapped to the same points,
/// used when only a city is known.
const Map<String, FakeGpsCoords> fakeGpsCityCoords = <String, FakeGpsCoords>{
  'frankfurt': FakeGpsCoords(50.1109, 8.6821, label: 'Frankfurt, DE'),
  'frankfurt am main': FakeGpsCoords(50.1109, 8.6821, label: 'Frankfurt, DE'),
  'amsterdam': FakeGpsCoords(52.3676, 4.9041, label: 'Amsterdam, NL'),
  'paris': FakeGpsCoords(48.8566, 2.3522, label: 'Paris, FR'),
  'london': FakeGpsCoords(51.5074, -0.1278, label: 'London, GB'),
  'new york': FakeGpsCoords(40.7128, -74.0060, label: 'New York, US'),
  'ashburn': FakeGpsCoords(38.9531, -77.4475, label: 'Ashburn, US'),
  'chicago': FakeGpsCoords(41.8781, -87.6298, label: 'Chicago, US'),
  'dallas': FakeGpsCoords(32.7767, -96.7970, label: 'Dallas, US'),
  'los angeles': FakeGpsCoords(34.0522, -118.2437, label: 'Los Angeles, US'),
  'san jose': FakeGpsCoords(37.3387, -121.8853, label: 'San Jose, US'),
  'miami': FakeGpsCoords(25.7617, -80.1918, label: 'Miami, US'),
  'dubai': FakeGpsCoords(25.2048, 55.2708, label: 'Dubai, AE'),
  'istanbul': FakeGpsCoords(41.0082, 28.9784, label: 'Istanbul, TR'),
  'helsinki': FakeGpsCoords(60.1699, 24.9384, label: 'Helsinki, FI'),
  'stockholm': FakeGpsCoords(59.3293, 18.0686, label: 'Stockholm, SE'),
  'warsaw': FakeGpsCoords(52.2297, 21.0122, label: 'Warsaw, PL'),
  'vienna': FakeGpsCoords(48.2082, 16.3738, label: 'Vienna, AT'),
  'zurich': FakeGpsCoords(47.3769, 8.5417, label: 'Zurich, CH'),
  'madrid': FakeGpsCoords(40.4168, -3.7038, label: 'Madrid, ES'),
  'milan': FakeGpsCoords(45.4642, 9.1900, label: 'Milan, IT'),
  'tokyo': FakeGpsCoords(35.6762, 139.6503, label: 'Tokyo, JP'),
  'singapore': FakeGpsCoords(1.3521, 103.8198, label: 'Singapore, SG'),
  'toronto': FakeGpsCoords(43.6532, -79.3832, label: 'Toronto, CA'),
  'sydney': FakeGpsCoords(-33.8688, 151.2093, label: 'Sydney, AU'),
  'tehran': FakeGpsCoords(35.6892, 51.3890, label: 'Tehran, IR'),
};

/// Best coordinates for a VPN exit, or null when nothing matches.
///
/// Priority: colo (most precise), then city, then country.
FakeGpsCoords? fakeGpsCoordsForExit({
  String? countryCode,
  String? city,
  String? colo,
}) {
  final coloKey = colo?.trim().toUpperCase();
  if (coloKey != null && coloKey.isNotEmpty) {
    final byColo = fakeGpsColoCoords[coloKey];
    if (byColo != null) return byColo;
  }
  final cityKey = city?.trim().toLowerCase();
  if (cityKey != null && cityKey.isNotEmpty) {
    final byCity = fakeGpsCityCoords[cityKey];
    if (byCity != null) return byCity;
  }
  final countryKey = countryCode?.trim().toUpperCase();
  if (countryKey != null && countryKey.isNotEmpty) {
    return fakeGpsCountryCoords[countryKey];
  }
  return null;
}
