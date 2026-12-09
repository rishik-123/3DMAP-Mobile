# Saifee Park 3D Mobile

Flutter companion app for the Saifee Park digital twin. It reuses the local OpenStreetMap extract and GLB from this repository and the existing Node/Vercel backend.

## Requirements

- Flutter 3.44+ and Dart 3.12+
- Android SDK (iOS builds require macOS/Xcode)
- A backend URL for remote GraphHopper walking routes and interior records

## Run

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=https://YOUR_BACKEND_HOST
```

For an Android emulator with the Node server running on the development computer, set `API_BASE_URL=http://10.0.2.2:4173`. Android cleartext HTTP is allowed only for local emulator addresses. Production needs HTTPS.

The app never contains the GraphHopper API key. Configure `GRAPHHOPPER_API_KEY` on the backend. Without `API_BASE_URL`, the bundled map, bundled 3D blockout, and offline route graph remain available.

## Build and check

```powershell
flutter analyze
flutter test
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR_BACKEND_HOST
```

The unit tests use the actual bundled OSM extract. Run the device smoke test on a connected Android device/emulator with `flutter test integration_test/app_smoke_test.dart -d DEVICE_ID`. On Windows, the iOS Runner project cannot be generated/built; generate/build iOS from macOS with Xcode.

## Capabilities and boundaries

- **Map:** local GeoJSON rendered by MapLibre as roads and 3D building extrusions. Map data is an offline Saifee Park/Marol extract, not a citywide map. Search matches names present in that extract.
- **Routing:** online pedestrian route requests go through `POST /api/navigation/route`; GraphHopper credentials stay server-side. Offline A* uses the bundled road graph only and can refuse a route when the current location or destination is outside it, too far from a mapped edge, or disconnected. The bundled extract can omit walkways, gates, access restrictions, and newer roads.
- **GPS camera guidance:** uses the device location and rear camera; it displays route progress and warns when the fix appears off-route. It does not overlay virtual buildings or guarantee road-level alignment. GPS accuracy depends on the device and surroundings.
- **3D:** the exterior map uses extruded OSM building shapes. The separate bundled GLB is a blockout model, not a surveyed high-accuracy twin. Backend GLB floors download on demand, are checked as GLB, cached locally, and limited to 80 MB per model. Videos stream from the backend and need a connection.
- **Interiors:** reads `GET /api/interiors` and `GET /api/interiors/:id/files/:name`. There is no upload/edit/delete UI in the mobile app.
- **Offline:** bundled map and blockout render without network. Offline A* works only within its OSM extract. Previously loaded interior metadata and downloaded GLB models are cached; routes outside the extract and video streaming need a working backend/network.

See [architecture](docs/MOBILE_ARCHITECTURE.md), [API contracts](docs/MOBILE_API.md), [offline behavior](docs/MOBILE_OFFLINE.md), [performance measurements](docs/MOBILE_PERFORMANCE.md), and [security review](docs/MOBILE_SECURITY.md).
"# 3DMAP-Mobile" 
