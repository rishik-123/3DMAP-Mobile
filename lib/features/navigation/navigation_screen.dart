import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../data/models/geo_point.dart';
import '../../data/models/place.dart';
import '../../data/models/route_plan.dart';
import '../../data/repositories/map_repository.dart';
import '../../data/repositories/navigation_progress.dart';
import '../../data/repositories/route_repository.dart';
import '../map/park_map.dart';

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({
    super.key,
    required this.map,
    required this.routes,
    required this.destination,
    required this.onDestination,
  });
  final MapData map;
  final RouteRepository routes;
  final Place? destination;
  final ValueChanged<Place> onDestination;
  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with WidgetsBindingObserver {
  Position? _position;
  RoutePlan? _route;
  RouteProgress? _progress;
  CameraController? _camera;
  StreamSubscription<Position>? _location;
  StreamSubscription<CompassEvent>? _compass;
  double? _heading;
  bool _busy = false, _guidance = false, _showRouteMap = false;
  String? _message;
  int _offRouteCount = 0;
  final _tracker = RouteProgressTracker();
  Place? _destination;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _destination = widget.destination;
  }

  @override
  void didUpdateWidget(covariant NavigationScreen old) {
    super.didUpdateWidget(old);
    if (old.destination?.id != widget.destination?.id) {
      _destination = widget.destination;
      _route = null;
      _progress = null;
    }
  }

  Future<bool> _ensureLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      setState(
        () => _message = 'Turn on device location services, then try again.',
      );
      return false;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(
        () => _message =
            'Location permission is needed. Allow it in app settings.',
      );
      return false;
    }
    return true;
  }

  Future<void> _startNavigation() async {
    final destination = _destination;
    if (destination == null) {
      setState(() => _message = 'Search and select a mapped place first.');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!await _ensureLocation()) return;
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (position.accuracy > 100)
        throw Exception(
          'GPS accuracy is about ${position.accuracy.round()} m. Move outdoors or wait for a better fix.',
        );
      final start = GeoPoint(position.latitude, position.longitude);
      final route = await widget.routes.route(start, destination);
      _tracker.reset();
      if (!mounted) return;
      setState(() {
        _position = position;
        _route = route;
        _progress = _tracker.update(start, route);
        _guidance = true;
        _offRouteCount = 0;
      });
      await _startCamera();
      await _compass?.cancel();
      _compass = FlutterCompass.events?.listen((event) {
        if (mounted && event.heading != null)
          setState(() => _heading = event.heading);
      });
      await _location?.cancel();
      _location =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 4,
              timeLimit: Duration(seconds: 30),
            ),
          ).listen(
            _onPosition,
            onError: (Object error) {
              if (mounted)
                setState(() => _message = 'GPS update stopped: $error');
            },
          );
    } catch (error) {
      if (mounted) setState(() => _message = 'No route started. $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startCamera() async {
    try {
      final cameras = await availableCameras();
      CameraDescription? rear;
      for (final camera in cameras) {
        if (camera.lensDirection == CameraLensDirection.back) {
          rear = camera;
          break;
        }
      }
      if (rear == null) {
        if (mounted)
          setState(
            () => _message = 'Route is active; this device has no rear camera.',
          );
        return;
      }
      final controller = CameraController(
        rear,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (error) {
      if (mounted)
        setState(
          () => _message =
              'Route is active; camera preview is unavailable: $error',
        );
    }
  }

  void _onPosition(Position position) {
    final route = _route;
    if (route == null || !mounted || position.accuracy > 100) return;
    final progress = _tracker.update(
      GeoPoint(position.latitude, position.longitude),
      route,
    );
    if (progress == null) return;
    _offRouteCount =
        progress.distanceFromRouteMeters >
            (position.accuracy > 25 ? position.accuracy : 25)
        ? _offRouteCount + 1
        : 0;
    setState(() {
      _position = position;
      _progress = progress;
      if (_offRouteCount >= 3)
        _message =
            'You appear to be away from this route. Tap Recalculate for a fresh route.';
    });
  }

  Future<void> _stopNavigation() async {
    await _location?.cancel();
    _location = null;
    await _compass?.cancel();
    _compass = null;
    final c = _camera;
    _camera = null;
    await c?.dispose();
    if (mounted)
      setState(() {
        _guidance = false;
        _showRouteMap = false;
        _route = null;
        _progress = null;
        _message = null;
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _location?.pause();
      final c = _camera;
      _camera = null;
      c?.dispose();
    } else if (state == AppLifecycleState.resumed && _guidance) {
      _location?.resume();
      _startCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _location?.cancel();
    _compass?.cancel();
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Place>(
                  initialValue:
                      widget.map.places.any((p) => p.id == _destination?.id)
                      ? _destination
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Destination',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  hint: const Text('Choose a mapped place'),
                  items: widget.map.places
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(p.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (p) {
                    if (p != null) {
                      setState(() {
                        _destination = p;
                        _route = null;
                      });
                      widget.onDestination(p);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : (_guidance ? _stopNavigation : _startNavigation),
                icon: Icon(_guidance ? Icons.stop : Icons.navigation),
                label: Text(
                  _busy
                      ? 'Wait'
                      : _guidance
                      ? 'Stop'
                      : 'Go',
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_guidance &&
                  !_showRouteMap &&
                  camera != null &&
                  camera.value.isInitialized)
                CameraPreview(camera)
              else
                ParkMap(
                  map: widget.map,
                  route: _route,
                  location: _position == null
                      ? null
                      : GeoPoint(_position!.latitude, _position!.longitude),
                  selectedPlace: _destination?.point,
                ),
              if (_guidance)
                Positioned(
                  top: 10,
                  right: 10,
                  child: IconButton.filledTonal(
                    onPressed: () {
                      if (_camera == null) {
                        _startCamera();
                      } else {
                        setState(() => _showRouteMap = !_showRouteMap);
                      }
                    },
                    icon: Icon(
                      _showRouteMap || camera == null
                          ? Icons.camera_alt_outlined
                          : Icons.map_outlined,
                    ),
                    tooltip: _showRouteMap || camera == null
                        ? 'Show camera'
                        : 'Show route map',
                  ),
                ),
              if (_route != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: _GuidanceCard(
                    position: _position,
                    route: _route!,
                    progress: _progress,
                    heading: _heading,
                    message: _message,
                    onRecalculate: _startNavigation,
                  ),
                ),
            ],
          ),
        ),
        if (_message != null && !_guidance)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text(
            'GPS quality varies by device and surroundings. Follow signs and safe pedestrian access.',
            style: TextStyle(fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

double _bearingDegrees(GeoPoint from, GeoPoint to) {
  final lat1 = from.latitude * math.pi / 180;
  final lat2 = to.latitude * math.pi / 180;
  final deltaLon = (to.longitude - from.longitude) * math.pi / 180;
  final y = math.sin(deltaLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(deltaLon);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

String _instructionForProgress(RoutePlan route, RouteProgress? progress) {
  if (route.steps.isEmpty) return 'Follow the highlighted route on the map.';
  var covered = 0.0;
  for (final step in route.steps) {
    covered += step.distanceMeters;
    if (progress == null || progress.completedMeters <= covered)
      return step.instruction;
  }
  return 'You are near the destination.';
}

class _BearingCue extends StatelessWidget {
  const _BearingCue({
    required this.position,
    required this.target,
    required this.heading,
  });
  final Position? position;
  final GeoPoint target;
  final double? heading;
  @override
  Widget build(BuildContext context) {
    final bearing = position == null
        ? null
        : _bearingDegrees(
            GeoPoint(position!.latitude, position!.longitude),
            target,
          );
    final relative = bearing == null || heading == null
        ? null
        : (bearing - heading! + 360) % 360;
    return Row(
      children: [
        if (relative != null)
          Transform.rotate(
            angle: relative * math.pi / 180,
            child: const Icon(Icons.navigation, size: 18),
          ),
        const SizedBox(width: 5),
        Text(
          bearing == null
              ? 'Route direction available'
              : relative == null
              ? 'Bearing ${bearing.round()} deg (compass unavailable)'
              : 'Turn toward ${bearing.round()} deg',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _GuidanceCard extends StatelessWidget {
  const _GuidanceCard({
    required this.position,
    required this.route,
    required this.progress,
    required this.heading,
    required this.message,
    required this.onRecalculate,
  });
  final Position? position;
  final RoutePlan route;
  final RouteProgress? progress;
  final double? heading;
  final String? message;
  final VoidCallback onRecalculate;
  @override
  Widget build(BuildContext context) {
    final remaining = progress?.remainingMeters;
    final source = route.source == RouteSource.graphhopper
        ? 'Online walking route'
        : 'Offline OSM route';
    return Card(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: .96),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    source,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (remaining != null)
                  Text(
                    remaining < 1000
                        ? '${remaining.round()} m left'
                        : '${(remaining / 1000).toStringAsFixed(1)} km left',
                  ),
              ],
            ),
            Text(
              _instructionForProgress(route, progress),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (progress != null)
              _BearingCue(
                position: position,
                target: progress!.nextPoint,
                heading: heading,
              ),
            if (position != null)
              Text(
                'GPS accuracy ?${position!.accuracy.round()} m',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (progress != null && progress!.distanceFromRouteMeters > 25)
              Text(
                'About ${progress!.distanceFromRouteMeters.round()} m from route',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (message != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onRecalculate,
                    child: const Text('Recalculate'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
