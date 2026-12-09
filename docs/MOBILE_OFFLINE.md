# Offline behavior

| Feature | Offline behavior |
|---|---|
| Park map | Bundled OSM GeoJSON stays available. Search covers only named features in that extract. |
| OSM building extrusions | Render from the bundled GeoJSON; shape/height are approximate and no 3D scan is implied. |
| Saifee Park blockout | Bundled GLB is available locally after app install. |
| GPS position | The device can provide GPS without internet after the user grants permission; signal quality varies. |
| Route | Local A* only works where the bundled road graph contains connected, nearby segments. It explicitly refuses unsupported/out-of-area requests. |
| Interior catalogue | Last successfully fetched metadata list is cached. A backend health check on connectivity return triggers a refresh. |
| Interior 3D model | A downloaded model remains cached for offline viewing. A new model needs the backend; files above the app's 80 MiB limit are rejected. |
| Walkthrough video | Streams from backend; not cached for offline playback. |
| Changes/uploads | Mobile app is read-only for interiors; no upload or synchronization of edits is provided. |

The mobile search is limited to names in the bundled Saifee Park/Marol extract; there is no citywide geocoding/search API in the existing backend. The app does not fabricate citywide map data. Kandivali, Saki Naka, or other locations outside the bundled area need a configured, reachable walking-route backend; their buildings/places will not appear in the local map search unless present in the bundle.
