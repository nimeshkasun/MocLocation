import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceResult {
  final String title;
  final String subtitle;
  final LatLng position;

  const PlaceResult(this.title, this.subtitle, this.position);
}

/// Free-text search + reverse geocoding via OpenStreetMap Nominatim (no API key).
/// Usage policy: max ~1 request/second, so callers debounce.
class Geocoding {
  static const _host = 'nominatim.openstreetmap.org';
  static const _headers = {
    'User-Agent': 'MocLocation-TestApp/1.0 (flutter)',
    'Accept-Language': 'en',
  };

  static Future<List<PlaceResult>> search(String query) async {
    if (query.trim().length < 3) return [];
    final uri = Uri.https(_host, '/search', {
      'q': query,
      'format': 'jsonv2',
      'limit': '6',
      'addressdetails': '0',
    });
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return [];
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.map((e) {
      final m = e as Map<String, dynamic>;
      final display = (m['display_name'] as String?) ?? '';
      final parts = display.split(', ');
      final name = (m['name'] as String?)?.isNotEmpty == true ? m['name'] as String : parts.first;
      final rest = parts.where((p) => p != name).take(3).join(', ');
      return PlaceResult(
        name,
        rest,
        LatLng(double.parse(m['lat'] as String), double.parse(m['lon'] as String)),
      );
    }).toList();
  }

  static Future<String?> reverse(LatLng p) async {
    try {
      final uri = Uri.https(_host, '/reverse', {
        'lat': p.latitude.toString(),
        'lon': p.longitude.toString(),
        'format': 'jsonv2',
        'zoom': '17',
      });
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final m = jsonDecode(res.body) as Map<String, dynamic>;
      final display = m['display_name'] as String?;
      if (display == null) return null;
      return display.split(', ').take(3).join(', ');
    } catch (_) {
      return null;
    }
  }

  /// Parses "12.34, 56.78" / "12.34 56.78" style input.
  static LatLng? parseCoordinates(String input) {
    final match = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[,;\s]\s*(-?\d+(?:\.\d+)?)\s*$').firstMatch(input);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) return null;
    return LatLng(lat, lng);
  }
}
