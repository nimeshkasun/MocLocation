import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import 'services/geocoding.dart';
import 'services/mock_platform.dart';
import 'services/places_store.dart';

enum MapStyle { dark, light, satellite }

class AppController extends ChangeNotifier {
  final PlacesStore places = PlacesStore();

  LatLng? selected;
  String? selectedAddress;
  bool resolvingAddress = false;

  MockStatus status = const MockStatus();
  SetupStatus setup = const SetupStatus();
  bool busy = false;

  double accuracy = 3;
  bool jitter = false;
  MapStyle mapStyle = MapStyle.dark;

  StreamSubscription<MockStatus>? _statusSub;
  Timer? _reverseDebounce;
  int _reverseToken = 0;

  bool get isMocking => status.running;
  bool get selectionIsMocked =>
      isMocking &&
      selected != null &&
      status.position != null &&
      const Distance().as(LengthUnit.Meter, selected!, status.position!) < 1;

  String get selectedLabel =>
      selectedAddress ?? (selected != null ? formatLatLng(selected!) : 'Dropped pin');

  Future<void> init() async {
    await places.load();
    final prefs = places.prefs;
    accuracy = prefs.getDouble('accuracy') ?? 3;
    jitter = prefs.getBool('jitter') ?? false;
    mapStyle = MapStyle.values[(prefs.getInt('mapStyle') ?? 0).clamp(0, MapStyle.values.length - 1)];
    final lat = prefs.getDouble('lastLat');
    final lng = prefs.getDouble('lastLng');
    if (lat != null && lng != null) selected = LatLng(lat, lng);

    if (MockPlatform.isAndroid) {
      _statusSub = MockPlatform.statusStream().listen(_onStatus);
      status = await MockPlatform.status();
      setup = await MockPlatform.checkSetup();
      if (status.running && status.position != null) {
        selected = status.position;
        selectedAddress = status.label;
      }
    }
    if (selected != null && selectedAddress == null) _resolveAddress(selected!);
    notifyListeners();
  }

  void _onStatus(MockStatus s) {
    final wasRunning = status.running;
    status = s;
    if (wasRunning && !s.running && s.error == 'not_mock_app') {
      refreshSetup();
    }
    notifyListeners();
  }

  Future<void> refreshSetup() async {
    if (!MockPlatform.isAndroid) return;
    setup = await MockPlatform.checkSetup();
    notifyListeners();
  }

  Future<void> requestPermissions() async {
    setup = await MockPlatform.requestPermissions();
    notifyListeners();
  }

  void select(LatLng p, {String? label}) {
    selected = p;
    selectedAddress = label;
    places.prefs
      ..setDouble('lastLat', p.latitude)
      ..setDouble('lastLng', p.longitude);
    notifyListeners();
    if (label == null) _resolveAddress(p);
  }

  void _resolveAddress(LatLng p) {
    _reverseDebounce?.cancel();
    final token = ++_reverseToken;
    resolvingAddress = true;
    notifyListeners();
    _reverseDebounce = Timer(const Duration(milliseconds: 700), () async {
      final address = await Geocoding.reverse(p);
      if (token != _reverseToken) return;
      resolvingAddress = false;
      selectedAddress = address;
      notifyListeners();
    });
  }

  Future<void> startMock() async {
    final p = selected;
    if (p == null) return;
    busy = true;
    notifyListeners();
    try {
      await MockPlatform.start(
        position: p,
        accuracy: accuracy,
        jitter: jitter,
        label: selectedAddress,
      );
      await places.addRecent(selectedLabel, p);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> stopMock() async {
    busy = true;
    notifyListeners();
    try {
      await MockPlatform.stop();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void setAccuracy(double v) {
    accuracy = v;
    places.prefs.setDouble('accuracy', v);
    notifyListeners();
  }

  void setJitter(bool v) {
    jitter = v;
    places.prefs.setBool('jitter', v);
    notifyListeners();
  }

  void setMapStyle(MapStyle s) {
    mapStyle = s;
    places.prefs.setInt('mapStyle', s.index);
    notifyListeners();
  }

  Future<void> toggleFavorite() async {
    final p = selected;
    if (p == null) return;
    await places.toggleFavorite(selectedLabel, p);
    notifyListeners();
  }

  bool get selectedIsFavorite => selected != null && places.isFavorite(selected!);

  Future<void> removeFavorite(SavedPlace place) async {
    await places.removeFavorite(place);
    notifyListeners();
  }

  Future<void> clearRecents() async {
    await places.clearRecents();
    notifyListeners();
  }

  /// Writes a GPX waypoint file usable by Xcode's "Simulate Location".
  Future<File> exportGpx() async {
    final p = selected!;
    final name = _xmlEscape(selectedLabel);
    final gpx = '''<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="MocLocation" xmlns="http://www.topografix.com/GPX/1/1">
  <wpt lat="${p.latitude.toStringAsFixed(7)}" lon="${p.longitude.toStringAsFixed(7)}">
    <name>$name</name>
  </wpt>
</gpx>
''';
    final dir = await getTemporaryDirectory();
    final safe = selectedLabel.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final trimmed = safe.length > 40 ? safe.substring(0, 40) : safe;
    final file = File('${dir.path}/MocLocation_$trimmed.gpx');
    await file.writeAsString(gpx);
    await places.addRecent(selectedLabel, p);
    notifyListeners();
    return file;
  }

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  @override
  void dispose() {
    _statusSub?.cancel();
    _reverseDebounce?.cancel();
    super.dispose();
  }
}

String formatLatLng(LatLng p) => '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';
