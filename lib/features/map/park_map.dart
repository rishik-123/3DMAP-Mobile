import 'dart:async';

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../data/models/geo_point.dart';
import '../../data/models/route_plan.dart';
import '../../data/repositories/map_repository.dart';

class ParkMap extends StatefulWidget {
  const ParkMap({
    super.key,
    required this.map,
    this.route,
    this.location,
    this.selectedPlace,
    this.onTapPlace,
  });
  final MapData map;
  final RoutePlan? route;
  final GeoPoint? location;
  final GeoPoint? selectedPlace;
  final ValueChanged<GeoPoint>? onTapPlace;

  @override
  State<ParkMap> createState() => _ParkMapState();
}

class _ParkMapState extends State<ParkMap> {
  MapLibreMapController? _controller;
  bool _layersReady = false;
  String? _mapError;

  static const _style =
      '{"version":8,"sources":{},"layers":[{"id":"park-background","type":"background","paint":{"background-color":"#dce7e1"}}]}';

  @override
  void didUpdateWidget(covariant ParkMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route != widget.route) _updateRoute();
    if (oldWidget.location != widget.location)
      _updatePoint('user-point-source', widget.location);
    if (oldWidget.selectedPlace != widget.selectedPlace)
      _updatePoint('selected-point-source', widget.selectedPlace);
  }

  Future<void> _configureLayers() async {
    final controller = _controller;
    if (controller == null || _layersReady) return;
    try {
      await controller.addGeoJsonSource('park-osm', widget.map.geoJson);
      await controller.addFillLayer(
        'park-osm',
        'park-landuse',
        const FillLayerProperties(
          fillColor: '#a8c79a',
          fillOpacity: 0.65,
          fillOutlineColor: '#8eaf83',
        ),
        filter: [
          'any',
          ['has', 'landuse'],
          ['has', 'leisure'],
          ['has', 'natural'],
        ],
      );
      await controller.addLineLayer(
        'park-osm',
        'park-roads',
        const LineLayerProperties(
          lineColor: '#8b7764',
          lineWidth: 2.2,
          lineOpacity: 0.9,
          lineCap: 'round',
          lineJoin: 'round',
        ),
        filter: ['has', 'highway'],
        minzoom: 13,
      );
      await controller.addFillExtrusionLayer(
        'park-osm',
        'park-buildings',
        const FillExtrusionLayerProperties(
          fillExtrusionColor: '#d4c2a7',
          fillExtrusionBase: 0,
          fillExtrusionHeight: [
            'min',
            90,
            [
              'max',
              4,
              [
                '*',
                [
                  'to-number',
                  ['get', 'building:levels'],
                  3,
                ],
                3.2,
              ],
            ],
          ],
          fillExtrusionOpacity: 0.96,
          fillExtrusionVerticalGradient: true,
        ),
        filter: ['has', 'building'],
        minzoom: 14,
      );
      await controller.addGeoJsonSource(
        'route-source',
        _routeGeoJson(widget.route),
      );
      await controller.addLineLayer(
        'route-source',
        'route-line',
        const LineLayerProperties(
          lineColor: '#0077cc',
          lineWidth: 5.5,
          lineOpacity: 0.98,
          lineCap: 'round',
          lineJoin: 'round',
        ),
      );
      await controller.addGeoJsonSource(
        'user-point-source',
        _pointGeoJson(widget.location),
      );
      await controller.addCircleLayer(
        'user-point-source',
        'user-point',
        const CircleLayerProperties(
          circleRadius: 8,
          circleColor: '#0284c7',
          circleStrokeColor: '#ffffff',
          circleStrokeWidth: 2.5,
        ),
      );
      await controller.addGeoJsonSource(
        'selected-point-source',
        _pointGeoJson(widget.selectedPlace),
      );
      await controller.addCircleLayer(
        'selected-point-source',
        'selected-point',
        const CircleLayerProperties(
          circleRadius: 7,
          circleColor: '#e11d48',
          circleStrokeColor: '#ffffff',
          circleStrokeWidth: 2,
        ),
      );
      _layersReady = true;
      if (mounted) setState(() => _mapError = null);
    } catch (error) {
      if (mounted)
        setState(
          () => _mapError = 'Could not draw the local map layers: $error',
        );
    }
  }

  void _updateRoute() {
    if (!_layersReady) return;
    _controller?.setGeoJsonSource('route-source', _routeGeoJson(widget.route));
  }

  void _updatePoint(String source, GeoPoint? point) {
    if (!_layersReady) return;
    _controller?.setGeoJsonSource(source, _pointGeoJson(point));
  }

  Future<void> focus(GeoPoint point) async {
    await _controller?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(point.latitude, point.longitude), 17),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      MapLibreMap(
        initialCameraPosition: const CameraPosition(
          target: LatLng(19.11413, 72.875916),
          zoom: 15.4,
          tilt: 48,
        ),
        styleString: _style,
        onMapCreated: (controller) => _controller = controller,
        onStyleLoadedCallback: () => unawaited(_configureLayers()),
        onMapClick: (_, point) =>
            widget.onTapPlace?.call(GeoPoint(point.latitude, point.longitude)),
        minMaxZoomPreference: const MinMaxZoomPreference(13, 20),
        rotateGesturesEnabled: true,
        tiltGesturesEnabled: true,
        compassEnabled: true,
        attributionEnabled: false,
      ),
      if (_mapError != null)
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Material(
            color: Colors.red.shade900,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _mapError!,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
      const Positioned(
        right: 8,
        bottom: 5,
        child: Text(
          '© OpenStreetMap contributors',
          style: TextStyle(fontSize: 9, color: Colors.black54),
        ),
      ),
    ],
  );

  @override
  void dispose() {
    _controller = null;
    super.dispose();
  }
}

Map<String, dynamic> _pointGeoJson(GeoPoint? point) => {
  'type': 'FeatureCollection',
  'features': point == null
      ? <Object>[]
      : [
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {
              'type': 'Point',
              'coordinates': [point.longitude, point.latitude],
            },
          },
        ],
};

Map<String, dynamic> _routeGeoJson(RoutePlan? route) => {
  'type': 'FeatureCollection',
  'features': route == null || route.points.length < 2
      ? <Object>[]
      : [
          {
            'type': 'Feature',
            'properties': <String, Object>{'source': route.source.name},
            'geometry': {
              'type': 'LineString',
              'coordinates': route.points
                  .map((p) => [p.longitude, p.latitude])
                  .toList(),
            },
          },
        ],
};
