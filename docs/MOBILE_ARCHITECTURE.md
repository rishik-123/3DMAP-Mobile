# Mobile architecture

## Data flow

- `MapData.load()` reads `public/data/saifee_park_osm.geojson` from Flutter assets and parses it off the UI isolate. It derives named places, road segments and the geographic coverage bounds.
- `ParkMap` gives this same GeoJSON to MapLibre as a local source. Background, land cover, roads, 3D building extrusions, selected place, GPS point and current route are rendered as local layers; no online map tiles are required.
- `RouteRepository` requests `POST /api/navigation/route` when `API_BASE_URL` is configured. That backend calls GraphHopper and returns route coordinates, distance and steps. Responses are checked for coordinates and endpoints. When the request fails, A* may use the bundled road graph if both endpoints can be snapped safely to connected road nodes. Otherwise it shows an unavailable message.
- A* uses road segment length as edge cost and straight-line distance as its heuristic. OSM segments become graph nodes/edges; private, `foot=no`, and motorway segments are skipped. The local graph is limited to the bundled extract and may not include all pedestrian links.
- GPS uses `geolocator`. Camera preview uses `camera`; the optional heading sensor comes from `flutter_compass`. The progress tracker projects GPS fixes onto the returned polyline and keeps progress from moving backwards. Poor GPS accuracy is ignored, and repeated large distance from the route requests the user to recalculate.
- `InteriorRepository` reads `GET /api/interiors` and stores the metadata list locally. A backend health/connectivity transition back online refreshes the metadata index. Selected GLB files stream from `GET /api/interiors/:id/files/:name`, are size/header checked, atomically cached, then served from a random loopback-only HTTP URL to the native GLB viewer. The local server is closed when the viewer exits. Walkthrough videos stream through `video_player`.

## Main files

- `lib/main.dart`: bootstrap, shared repositories, tabs and OSM place search.
- `lib/core/config/app_config.dart`: `API_BASE_URL` validation; HTTPS required except local development hosts.
- `lib/core/network/api_client.dart`: health, routing, interiors and streamed files.
- `lib/data/repositories/map_repository.dart`: actual OSM bundle parser and index.
- `lib/data/repositories/route_repository.dart`: online-first route selection and local A*.
- `lib/data/repositories/navigation_progress.dart`: GPS-to-polyline progress.
- `lib/features/map/park_map.dart`: local MapLibre layers.
- `lib/features/navigation/navigation_screen.dart`: permission, GPS, camera, route progress and off-route state.
- `lib/features/interiors/interiors_screen.dart`: read-only floor catalogue, model/video screens.
- `lib/features/model/model_screen.dart`: bundled blockout viewer.
- `lib/core/storage/asset_cache.dart` and `local_model_server.dart`: on-device interior model cache and scoped viewer URL.

## Build variants

```powershell
flutter run --dart-define=API_BASE_URL=https://your-backend-host
flutter build apk --release --dart-define=API_BASE_URL=https://your-backend-host
```

No GraphHopper secret belongs in a Flutter define or app binary; the backend reads `GRAPHHOPPER_API_KEY`. Android emulator access to a development computer's port 4173 uses `http://10.0.2.2:4173`. Physical devices should use a reachable HTTPS backend or a trusted LAN host during development.

See [MOBILE_API.md](MOBILE_API.md) for exact request/response contracts and [MOBILE_OFFLINE.md](MOBILE_OFFLINE.md) for the offline feature matrix. Measured artifact sizes and uncollected performance metrics are in [MOBILE_PERFORMANCE.md](MOBILE_PERFORMANCE.md).
