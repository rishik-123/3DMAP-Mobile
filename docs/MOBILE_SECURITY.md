# Mobile security and privacy review

## Mobile app choices

- No GraphHopper API key or other server credential is bundled. Route requests go through the existing server endpoint.
- The app only calls interior read endpoints. It does not expose the server's upload, create, update or delete actions.
- Backend URL credentials, query strings and fragments are rejected. HTTPS is required except for explicitly local development hosts.
- Android disables general cleartext traffic and permits it only for loopback/emulator development addresses.
- Camera and location permissions are declared and requested only when GPS guidance starts. Audio recording is not requested.
- Interior GLB downloads stream to a temporary file, cap at 80 MiB, check the GLB magic header, compare byte count and the backend?s `glbSha256` when available, then rename atomically. Temporary download fragments are removed after failure.
- Cached interior GLBs are stored in app support storage. They are not encrypted and may be removed by clearing app data/uninstalling.
- A random, short-lived loopback URL serves one model to the native viewer. The server only accepts GET/HEAD to that URL and closes when the viewer is dismissed.

## Backend security issue to address before public interior uploads

Source review of `server/api.mjs` shows interior upload/import/update/delete endpoints are not protected by user authentication. CORS rules do not authenticate a native mobile app. The mobile app omits those controls, but a person can still call public server endpoints directly if the deployed backend exposes them. Add server-side authentication/authorization and deployment-level request limits before enabling public write access. Keep `GRAPHHOPPER_API_KEY` in server environment settings, rotate any key that was posted or committed, and do not put it in app configuration.

The server has a CORS allowlist and a 30-requests-per-minute-per-IP limit for routing, plus upload validation and path checks. These controls do not replace authentication for writes. The source server currently adds `X-Content-Type-Options: nosniff`; production TLS/HSTS and a broader browser security-header policy need to be configured at the hosting proxy. Route-limit state is process-local. A dependency vulnerability audit was not run as part of this mobile implementation.

The app makes network requests for route/interior features and accesses GPS/camera after the user starts guidance. Location and camera data are not uploaded by this client; the route request sends the start and destination coordinates to the configured backend.

## Remaining verification

- Android runtime permission prompts and vendor camera/compass behavior must be checked on a physical device.
- This Windows workspace cannot build or sign iOS apps; iOS needs macOS and Xcode.
- Model size/triangle count can affect memory and frame rate. The 80 MiB download ceiling is a storage guard, not a guarantee that every device can render a model smoothly.
