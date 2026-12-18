import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

class SetupStatus {
  final bool locationPermission;
  final bool notificationPermission;
  final bool developerOptions;
  final bool mockApp;

  const SetupStatus({
    this.locationPermission = false,
    this.notificationPermission = false,
    this.developerOptions = false,
    this.mockApp = false,
  });

  bool get ready => locationPermission && mockApp;

  factory SetupStatus.fromMap(Map<dynamic, dynamic> m) => SetupStatus(
        locationPermission: m['locationPermission'] == true,
        notificationPermission: m['notificationPermission'] == true,
        developerOptions: m['developerOptions'] == true,
        // If the app is already the mock app, developer options are necessarily on.
        mockApp: m['mockApp'] == true,
      );
}

class MockStatus {
  final bool running;
  final LatLng? position;
  final String? label;
  final String? error;
  final DateTime? startedAt;

  const MockStatus({
    this.running = false,
    this.position,
    this.label,
    this.error,
    this.startedAt,
  });

  factory MockStatus.fromMap(Map<dynamic, dynamic> m) {
    final running = m['running'] == true;
    final lat = (m['lat'] as num?)?.toDouble();
    final lng = (m['lng'] as num?)?.toDouble();
    final started = (m['startedAt'] as num?)?.toInt() ?? 0;
    return MockStatus(
      running: running,
      position: running && lat != null && lng != null ? LatLng(lat, lng) : null,
      label: m['label'] as String?,
      error: m['error'] as String?,
      startedAt: started > 0 ? DateTime.fromMillisecondsSinceEpoch(started) : null,
    );
  }
}

class MockException implements Exception {
  final String code;
  final String message;
  MockException(this.code, this.message);
  @override
  String toString() => message;
}

/// Thin wrapper over the native `moc_location/*` channels.
class MockPlatform {
  static const _control = MethodChannel('moc_location/control');
  static const _events = EventChannel('moc_location/status');

  static bool get isAndroid => Platform.isAndroid;

  /// Only Android can override the GPS for every app on the device.
  static bool get supportsSystemMock => Platform.isAndroid;

  static Stream<MockStatus> statusStream() {
    if (!isAndroid) return const Stream.empty();
    return _events
        .receiveBroadcastStream()
        .map((e) => MockStatus.fromMap(e as Map<dynamic, dynamic>));
  }

  static Future<SetupStatus> checkSetup() async {
    if (!isAndroid) return const SetupStatus();
    final m = await _control.invokeMethod<Map<dynamic, dynamic>>('checkSetup');
    return SetupStatus.fromMap(m ?? const {});
  }

  static Future<SetupStatus> requestPermissions() async {
    final m = await _control.invokeMethod<Map<dynamic, dynamic>>('requestPermissions');
    return SetupStatus.fromMap(m ?? const {});
  }

  static Future<bool> openDeveloperOptions() async =>
      await _control.invokeMethod<bool>('openDeveloperOptions') ?? false;

  static Future<void> openAppSettings() => _control.invokeMethod('openAppSettings');

  static Future<void> start({
    required LatLng position,
    double accuracy = 3,
    double altitude = 10,
    bool jitter = false,
    String? label,
  }) async {
    try {
      await _control.invokeMethod('startMock', {
        'lat': position.latitude,
        'lng': position.longitude,
        'accuracy': accuracy,
        'altitude': altitude,
        'jitter': jitter,
        'label': label,
      });
    } on PlatformException catch (e) {
      throw MockException(e.code, e.message ?? 'Could not start mocking');
    }
  }

  static Future<void> stop() => _control.invokeMethod('stopMock');

  static Future<MockStatus> status() async {
    if (!isAndroid) return const MockStatus();
    final m = await _control.invokeMethod<Map<dynamic, dynamic>>('status');
    return MockStatus.fromMap(m ?? const {});
  }

  static Future<LatLng?> lastKnownLocation() async {
    try {
      final m = await _control
          .invokeMethod<Map<dynamic, dynamic>>('lastKnownLocation')
          .timeout(const Duration(seconds: 10));
      if (m == null) return null;
      return LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble());
    } catch (_) {
      return null;
    }
  }
}
