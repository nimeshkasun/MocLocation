import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../app_controller.dart';
import '../services/mock_platform.dart';
import '../theme.dart';
import '../widgets/location_panel.dart';
import '../widgets/markers.dart';
import '../widgets/search_bar.dart';
import '../widgets/sheets.dart';
import 'setup_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppController app;
  const HomeScreen({super.key, required this.app});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  final _map = MapController();
  bool _mapReady = false;
  bool _userMovedMap = false;
  AnimationController? _flight;
  Timer? _clock;

  AppController get app => widget.app;

  static const _maxPanelWidth = 560.0;

  static const _fallbackCenter = LatLng(40.758, -73.9855); // Times Square

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Re-render the elapsed timer in the LIVE chip.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (app.isMocking && mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialCamera());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flight?.dispose();
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      app.refreshSetup();
      app.startLocationUpdates(request: false);
    } else if (state == AppLifecycleState.paused) {
      // No need to track the real location while we're in the background.
      app.stopLocationUpdates();
    }
  }

  /// Opens on the mocked spot if mocking, otherwise centres on the user's real
  /// location as soon as the first fix arrives (unless they've already panned).
  Future<void> _initialCamera() async {
    if (app.isMocking) return; // map already opens on the mocked spot
    try {
      final here = await app.firstFix.timeout(const Duration(seconds: 20));
      if (mounted && !_userMovedMap && !app.isMocking) _flyTo(here, zoom: 16);
    } on TimeoutException {
      // No fix yet – stay where we are.
    }
  }

  // ------------------------------------------------------------------ camera

  void _flyTo(LatLng dest, {double? zoom}) {
    if (!_mapReady) return;
    final cam = _map.camera;
    final latTween = Tween(begin: cam.center.latitude, end: dest.latitude);
    final lngTween = Tween(begin: cam.center.longitude, end: dest.longitude);
    final zoomTween = Tween(begin: cam.zoom, end: zoom ?? cam.zoom.clamp(14.0, 18.0));
    _flight?.dispose();
    final c = _flight = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    final curve = CurvedAnimation(parent: c, curve: Curves.easeInOutCubic);
    c.addListener(() {
      _map.move(LatLng(latTween.evaluate(curve), lngTween.evaluate(curve)), zoomTween.evaluate(curve));
    });
    c.forward();
  }

  void _pick(LatLng p, String? label, {bool fly = true}) {
    app.select(p, label: label);
    if (fly) _flyTo(p, zoom: 16);
  }

  Future<void> _locateMe() async {
    final here = await app.currentPosition();
    if (!mounted) return;
    if (here == null) {
      if (app.locationDenied) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Location permission is off for GeoWarp.'),
              action: SnackBarAction(label: 'Settings', onPressed: Geolocator.openAppSettings),
            ),
          );
      } else {
        _snack('Couldn\'t get a location fix. Is Location turned on?');
      }
      return;
    }
    _flyTo(here, zoom: 16);
  }

  // ----------------------------------------------------------------- actions

  Future<void> _start() async {
    try {
      final wasRunning = app.isMocking;
      await app.startMock();
      if (!mounted) return;
      _snack(
        wasRunning ? 'Teleported ⚡ every app now sees the new spot' : 'Mocking started — switch to any app',
      );
    } on MockException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_mock_app' || e.code == 'no_permission') {
        await app.refreshSetup();
        _openSetup();
      } else {
        _snack(e.message);
      }
    }
  }

  Future<void> _stop() async {
    await app.stopMock();
    if (mounted) _snack('Mocking stopped — back to real GPS');
  }

  void _openSetup() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) => SetupScreen(app: app),
        transitionsBuilder: (_, a, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );
  }

  Future<void> _exportGpx() async {
    final file = await app.exportGpx();
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'GeoWarp GPX'));
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  // ------------------------------------------------------------------- tiles

  TileLayer _tiles() {
    switch (app.mapStyle) {
      // OpenStreetMap standard tiles: free, no API key (CARTO basemaps now require one).
      // Midnight is the same tiles run through flutter_map's dark-mode colour filter.
      case MapStyle.dark:
        return TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.hellixit.geowarp',
          maxNativeZoom: 19,
          tileBuilder: darkModeTileBuilder,
        );
      case MapStyle.light:
        return TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.hellixit.geowarp',
          maxNativeZoom: 19,
        );
      case MapStyle.satellite:
        return TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.hellixit.geowarp',
          maxNativeZoom: 19,
        );
    }
  }

  String get _attribution => app.mapStyle == MapStyle.satellite
      ? '© Esri, Maxar, Earthstar Geographics'
      : '© OpenStreetMap contributors';

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final mocked = app.status.position;
        final selected = app.selected;
        final showPin = selected != null && !app.selectionIsMocked;
        // On Android the device location *is* the mock while the service runs,
        // so the blue dot only shows the real position when not mocking.
        final real = (MockPlatform.isAndroid && app.isMocking) ? null : app.realPosition;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: selected ?? _fallbackCenter,
                  initialZoom: selected != null ? 15 : 3,
                  minZoom: 2,
                  maxZoom: 19,
                  backgroundColor: app.mapStyle == MapStyle.light ? const Color(0xFFE9EEF6) : AppColors.bg,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onMapReady: () => _mapReady = true,
                  onPositionChanged: (_, hasGesture) {
                    if (hasGesture) _userMovedMap = true;
                  },
                  onTap: (_, p) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    _pick(p, null, fly: false);
                  },
                  onLongPress: (_, p) => _pick(p, null, fly: false),
                ),
                children: [
                  _tiles(),
                  if (real != null && app.realAccuracy > 0)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: real,
                          radius: app.realAccuracy,
                          useRadiusInMeter: true,
                          color: AppColors.blueDot.withValues(alpha: 0.14),
                          borderColor: AppColors.blueDot.withValues(alpha: 0.35),
                          borderStrokeWidth: 1,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (real != null)
                        Marker(
                          point: real,
                          width: 60,
                          height: 60,
                          child: const IgnorePointer(child: BlueDot()),
                        ),
                      if (mocked != null)
                        Marker(
                          point: mocked,
                          width: 90,
                          height: 90,
                          child: const IgnorePointer(child: PulsingDot()),
                        ),
                      if (showPin)
                        Marker(
                          key: ValueKey(selected),
                          point: selected,
                          width: 48,
                          height: 60,
                          alignment: Alignment.topCenter,
                          child: const IgnorePointer(child: SelectionPin()),
                        ),
                    ],
                  ),
                ],
              ),

              // Right: map controls
              Positioned(
                right: 14,
                top: MediaQuery.of(context).padding.top + 140,
                child: Column(
                  children: [
                    GlassIconButton(
                      icon: Icons.layers_rounded,
                      tooltip: 'Map style',
                      onTap: () => showGlassSheet(context, (_) => MapStyleSheet(app: app)),
                    ),
                    const SizedBox(height: 10),
                    GlassIconButton(
                      icon: Icons.bookmarks_rounded,
                      tooltip: 'Saved & recent places',
                      onTap: () => showGlassSheet(
                        context,
                        (_) => SavedPlacesSheet(app: app, onPick: (p, name) => _pick(p, name)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    GlassIconButton(icon: Icons.near_me_rounded, tooltip: 'My location', onTap: _locateMe),
                    if (mocked != null) ...[
                      const SizedBox(height: 10),
                      GlassIconButton(
                        icon: Icons.satellite_alt_rounded,
                        color: AppColors.live,
                        tooltip: 'Go to mocked location',
                        onTap: () => _flyTo(mocked, zoom: 16),
                      ),
                    ],
                    if (MockPlatform.isAndroid) ...[
                      const SizedBox(height: 10),
                      GlassIconButton(
                        icon: app.setup.ready ? Icons.verified_rounded : Icons.warning_amber_rounded,
                        color: app.setup.ready ? AppColors.textDim : AppColors.amber,
                        tooltip: 'Setup',
                        onTap: _openSetup,
                      ),
                    ],
                  ],
                ),
              ),

              // Bottom: panel
              Positioned(
                left: 12,
                right: 12,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 12),
                  // On tablets and Chromebooks keep the card phone-width, bottom-left,
                  // so the map stays visible instead of a screen-wide slab.
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _maxPanelWidth),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 6, bottom: 6),
                            child: Text(
                              _attribution,
                              style: TextStyle(
                                fontSize: 10,
                                color: (app.mapStyle == MapStyle.light ? Colors.black : Colors.white)
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                          LocationPanel(
                            app: app,
                            onStart: _start,
                            onStop: _stop,
                            onOpenSetup: _openSetup,
                            onExportGpx: _exportGpx,
                            onIosHelp: () => showGlassSheet(
                              context,
                              (_) => IosHelpSheet(position: app.selected, onExportGpx: _exportGpx),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Top: search + live status. Last in the stack so its results
              // dropdown draws above the map controls and the bottom card.
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: _maxPanelWidth),
                        child: PlaceSearchBar(onPicked: (p, label) => _pick(p, label)),
                      ),
                      const SizedBox(height: 10),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SizeTransition(sizeFactor: a, axisAlignment: -1, child: child),
                        ),
                        child: app.isMocking ? _liveChip() : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _liveChip() {
    final started = app.status.startedAt;
    var elapsed = '';
    if (started != null) {
      final d = DateTime.now().difference(started);
      final h = d.inHours;
      final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
      elapsed = h > 0 ? ' · $h:$m:$s' : ' · $m:$s';
    }
    return Glass(
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LiveDot(),
          const SizedBox(width: 8),
          Text(
            'LIVE  ·  System location mocked$elapsed',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.live,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
