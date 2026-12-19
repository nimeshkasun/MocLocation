import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedPlace {
  final String name;
  final LatLng position;
  final DateTime savedAt;

  SavedPlace(this.name, this.position, this.savedAt);

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': position.latitude,
        'lng': position.longitude,
        'at': savedAt.millisecondsSinceEpoch,
      };

  factory SavedPlace.fromJson(Map<String, dynamic> m) => SavedPlace(
        m['name'] as String,
        LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
        DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
      );

  bool samePlace(LatLng p) =>
      (position.latitude - p.latitude).abs() < 1e-6 && (position.longitude - p.longitude).abs() < 1e-6;
}

class PlacesStore {
  static const _favKey = 'favorites';
  static const _recentKey = 'recents';
  static const _maxRecents = 15;

  late SharedPreferences _prefs;
  List<SavedPlace> favorites = [];
  List<SavedPlace> recents = [];

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    favorites = _read(_favKey);
    recents = _read(_recentKey);
  }

  SharedPreferences get prefs => _prefs;

  List<SavedPlace> _read(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => SavedPlace.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(String key, List<SavedPlace> list) =>
      _prefs.setString(key, jsonEncode(list.map((e) => e.toJson()).toList()));

  bool isFavorite(LatLng p) => favorites.any((f) => f.samePlace(p));

  Future<void> toggleFavorite(String name, LatLng p) async {
    if (isFavorite(p)) {
      favorites.removeWhere((f) => f.samePlace(p));
    } else {
      favorites.insert(0, SavedPlace(name, p, DateTime.now()));
    }
    await _write(_favKey, favorites);
  }

  Future<void> removeFavorite(SavedPlace place) async {
    favorites.remove(place);
    await _write(_favKey, favorites);
  }

  Future<void> addRecent(String name, LatLng p) async {
    recents.removeWhere((r) => r.samePlace(p));
    recents.insert(0, SavedPlace(name, p, DateTime.now()));
    if (recents.length > _maxRecents) recents = recents.sublist(0, _maxRecents);
    await _write(_recentKey, recents);
  }

  Future<void> clearRecents() async {
    recents.clear();
    await _write(_recentKey, recents);
  }
}
