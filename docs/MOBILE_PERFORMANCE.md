# Mobile performance measurements

## Measured artifacts (this workspace)

- Bundled OpenStreetMap GeoJSON: **962,186 bytes** (about 0.92 MiB).
- Bundled Saifee Park GLB: **3,584,924 bytes** (about 3.42 MiB).
- Android **debug universal APK**: **238,444,285 bytes** (about 227.5 MiB). This debug artifact includes the 81.7 MB Dart kernel snapshot and native libraries for x86_64, arm64-v8a, and armeabi-v7a; it is not a release-size measurement.
- Flutter unit suite passed against the bundled data; its test process reported completion in roughly one second. This is a Windows test-host observation, not a phone benchmark.
- Android debug APK build succeeded. A basic emulator smoke test opened the app/map and Interiors screen. An expanded emulator run did not complete reliably: the emulator became unavailable during the GLB-viewer check. That run is not counted as a 3D viewer pass.

## Measurements not collected

No reliable frame-rate (FPS), device RAM, cold app-start time, GLB render time, or cache-hit latency has been measured on a physical phone. The available Android emulator was unstable in the extended rendering run. Do not use the implementation as proof that those targets have been met.

## Implemented resource controls

- The bundled map JSON is parsed in a background isolate.
- Map and 3D tabs are mounted only when first opened; the large 3D model does not load on initial map launch.
- Map, roads and buildings come from one local GeoJSON source; no remote raster tiles are requested.
- Interior GLB downloads stream to disk, deduplicate concurrent downloads, are limited to 80 MiB, checked against metadata length/checksum and GLB header, and cached by record/file/checksum.
- GPS progress precomputes polyline lengths once per route rather than redoing that work on each fix.
- Videos stream on demand and require a network connection.

## Not implemented or not measured

No GLB LOD generation, texture transcoding/compression, background downloads, automatic map-region downloads, or device-specific FPS/memory benchmark suite is present. The exterior OSM extrusions are deliberately simplified. A release App Bundle/per-ABI download size still needs to be measured in CI and on target devices.
