import CoreLocation
import Flutter
import UIKit

/// iOS has no public API that lets an app override the device's GPS for other apps.
/// This channel only provides a one-shot real location (to centre the map); the Dart
/// side offers GPX export + developer-tool instructions for device-wide simulation.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, CLLocationManagerDelegate {
  private let locationManager = CLLocationManager()
  private var pendingResults: [FlutterResult] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyBest
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // iOS 27 requires the UIScene lifecycle: the engine is created by FlutterSceneDelegate,
  // so plugins and channels are registered here instead of on window.rootViewController.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "moc_location/control",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "platformInfo":
        result([
          "platform": "ios",
          "supportsSystemMock": false,
          "sdk": UIDevice.current.systemVersion,
        ])
      case "lastKnownLocation":
        self.requestLocation(result)
      case "status":
        result(["running": false])
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func requestLocation(_ result: @escaping FlutterResult) {
    pendingResults.append(result)
    switch locationManager.authorizationStatus {
    case .notDetermined:
      locationManager.requestWhenInUseAuthorization()
    case .denied, .restricted:
      flush(nil)
    default:
      locationManager.requestLocation()
    }
  }

  private func flush(_ location: CLLocation?) {
    let payload: Any? = location.map {
      ["lat": $0.coordinate.latitude, "lng": $0.coordinate.longitude]
    }
    pendingResults.forEach { $0(payload) }
    pendingResults.removeAll()
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard !pendingResults.isEmpty else { return }
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
    case .denied, .restricted: flush(nil)
    default: break
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    flush(locations.last)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    flush(nil)
  }
}
