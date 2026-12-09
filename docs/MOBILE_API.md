# Mobile-to-backend API contract

The Flutter app uses the existing Node API; no mobile-specific backend endpoint was added. Set `API_BASE_URL` to the deployed backend origin when building. The GraphHopper key stays in the server environment as `GRAPHHOPPER_API_KEY`.

| Request | Mobile use | Response shape |
|---|---|---|
| `GET /api/health` | Confirm backend availability | `{ "ok": true, ... }` |
| `POST /api/navigation/route` | Online walking route | Request below; response contains `points`, `totalDistanceMeters`, `steps` |
| `GET /api/interiors` | Read floor/building index | `{ "interiors": [...] }` |
| `GET /api/interiors/:id/files/:name` | Stream a model or video | Binary body; interior API supports HTTP Range for video |

Walking route request:

```json
{
  "start": { "latitude": 19.114, "longitude": 72.876 },
  "destination": { "latitude": 19.115, "longitude": 72.877 }
}
```

Route response uses GeoJSON coordinate order for `points` (`[longitude, latitude]`), plus a distance in metres and instruction objects with `instruction`, `streetName`, and `distanceMeters`. The app validates coordinate ranges and checks that route endpoints are near the requested points before drawing the route.

The interior index stores building/floor metadata, room entries, and optional `model`/`video` file records. For converted models, the backend's `glbSha256` is the checksum for the delivered `model.glb`; `sha256` can be the original uploaded source checksum. The app uses `glbSha256` where present and verifies delivered byte count and checksum while streaming. Older records without `glbSha256` still get size and GLB-header validation.

The app does not call `POST /api/uploads`, `POST /api/interiors`, `PATCH /api/interiors/:id`, or `DELETE /api/interiors/:id`.

## Failure behavior

- Route provider unavailable/invalid/no route: use local A* only when the downloaded road graph can connect both points; otherwise show a route-unavailable reason.
- Backend missing: local OSM map, bundled GLB, GPS positioning and in-area A* remain usable; server interiors and off-area routes do not.
- Interior fetch failure: use saved metadata if available and show a cached/offline status. A new model cannot be downloaded offline, but a model already in the local cache can still be opened.
- Interrupted model downloads remove the temporary file and do not replace the previous cache entry.

CORS applies to browser clients. Native Flutter requests do not use browser CORS enforcement, so CORS is not an authentication method for the mobile app.
