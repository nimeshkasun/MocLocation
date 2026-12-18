# GeoWarp

Pick a spot on the map and make the whole device believe it's there. Built with Flutter for testing location-based apps.

## Android

GeoWarp runs a foreground service that feeds the chosen location to the GPS, network and fused location providers once a second. Every app sees it, Google Maps included, even while GeoWarp is in the background or the screen is off.

One-time setup (the app has a checklist for it):

1. Allow location and notifications.
2. Turn on Developer options (Settings › About phone › tap Build number 7 times).
3. In Developer options › Select mock location app, choose **GeoWarp**.

## iOS

iOS doesn't let an app override the GPS for other apps. GeoWarp picks the location and exports a GPX file, and the in-app help (?) has copyable commands for spoofing from a Mac:

```sh
xcrun devicectl list devices                     # find the device ID
xcrun devicectl device simulate location coordinate --device <UDID> --latitude <lat> --longitude <lng>
xcrun devicectl device simulate location clear --device <UDID>
```

## Development

```sh
flutter pub get
flutter run --release            # pick the device when prompted
```

Map tiles: © OpenStreetMap contributors; satellite imagery © Esri. Search uses OpenStreetMap Nominatim.
