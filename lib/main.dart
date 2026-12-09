import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import 'core/network/api_client.dart';
import 'core/storage/asset_cache.dart';
import 'data/models/place.dart';
import 'data/repositories/interior_repository.dart';
import 'data/repositories/map_repository.dart';
import 'data/repositories/route_repository.dart';
import 'features/interiors/interiors_screen.dart';
import 'features/map/park_map.dart';
import 'features/model/model_screen.dart';
import 'features/navigation/navigation_screen.dart';
import 'features/shared/startup_failure_view.dart';

void main() => runApp(const SaifeeParkApp());

class SaifeeParkApp extends StatelessWidget {
  const SaifeeParkApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Saifee Park 3D',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff087f73)),
      useMaterial3: true,
    ),
    home: const _Bootstrap(),
  );
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late final Future<MapData> _map = MapData.load();
  late final ApiClient _api = ApiClient();
  late final AssetCache _cache = AssetCache(_api);
  late final InteriorRepository _interiors = InteriorRepository(
    api: _api,
    cache: _cache,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<MapData>(
    future: _map,
    builder: (context, snapshot) {
      if (snapshot.hasError)
        return StartupFailureView(message: snapshot.error.toString());
      if (!snapshot.hasData)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return _AppShell(
        map: snapshot.data!,
        api: _api,
        cache: _cache,
        interiors: _interiors,
      );
    },
  );
}

class _AppShell extends StatefulWidget {
  const _AppShell({
    required this.map,
    required this.api,
    required this.cache,
    required this.interiors,
  });
  final MapData map;
  final ApiClient api;
  final AssetCache cache;
  final InteriorRepository interiors;
  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  int _tab = 0;
  final Set<int> _visitedTabs = {0};
  Place? _destination;
  bool _backendOnline = false;
  bool _statusCheckInFlight = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  late final RouteRepository _routes = RouteRepository(
    map: widget.map,
    api: widget.api,
  );

  @override
  void initState() {
    super.initState();
    _refreshBackendStatus();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      if (results.any((result) => result != ConnectivityResult.none)) {
        _refreshBackendStatus();
      } else if (mounted) {
        setState(() => _backendOnline = false);
      }
    });
  }

  Future<void> _refreshBackendStatus() async {
    if (_statusCheckInFlight) return;
    _statusCheckInFlight = true;
    try {
      var online = false;
      try {
        online = widget.api.configured && await widget.api.health();
      } catch (_) {
        online = false;
      }
      final justConnected = online && !_backendOnline;
      if (!mounted) return;
      setState(() => _backendOnline = online);
      if (justConnected) await widget.interiors.list(refresh: true);
    } finally {
      _statusCheckInFlight = false;
    }
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = List<Widget>.generate(4, (index) {
      if (!_visitedTabs.contains(index)) return const SizedBox.shrink();
      return switch (index) {
        0 => _MapPage(
          map: widget.map,
          destination: _destination,
          onDestination: (p) => setState(() => _destination = p),
        ),
        1 => NavigationScreen(
          map: widget.map,
          routes: _routes,
          destination: _destination,
          onDestination: (p) => setState(() => _destination = p),
        ),
        2 => InteriorsScreen(repository: widget.interiors),
        _ => const ModelScreen(),
      };
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saifee Park 3D'),
        actions: [
          IconButton(
            tooltip: 'Search mapped places',
            icon: const Icon(Icons.search),
            onPressed: _choosePlace,
          ),
          IconButton(
            tooltip: _backendOnline ? 'Backend online' : 'Backend offline',
            icon: Icon(
              _backendOnline
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
            ),
            onPressed: _showBackendStatus,
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() {
          _tab = value;
          _visitedTabs.add(value);
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.navigation_outlined),
            selectedIcon: Icon(Icons.navigation),
            label: 'GPS',
          ),
          NavigationDestination(
            icon: Icon(Icons.meeting_room_outlined),
            selectedIcon: Icon(Icons.meeting_room),
            label: 'Interiors',
          ),
          NavigationDestination(
            icon: Icon(Icons.view_in_ar_outlined),
            selectedIcon: Icon(Icons.view_in_ar),
            label: '3D Twin',
          ),
        ],
      ),
    );
  }

  Future<void> _choosePlace() async {
    final selected = await showSearch<Place?>(
      context: context,
      delegate: _PlaceSearch(widget.map.places),
    );
    if (selected != null && mounted) {
      setState(() => _destination = selected);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Destination set to ${selected.name}. Open GPS to start navigation.',
          ),
        ),
      );
    }
  }

  Future<void> _showBackendStatus() async {
    await _refreshBackendStatus();
    bool configured;
    try {
      configured = widget.api.configured;
    } catch (_) {
      configured = false;
    }
    final online = _backendOnline;
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backend connection'),
        content: Text(
          !configured
              ? 'API_BASE_URL is not set. The bundled map and local Saifee Park/Marol routing are available.\n\nSet --dart-define=API_BASE_URL=https://your-api-host to enable remote walking routes and interior downloads.'
              : online
              ? 'Backend health check succeeded.'
              : 'Backend URL is set, but the health check failed. Local map and covered offline routes remain available.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _MapPage extends StatefulWidget {
  const _MapPage({
    required this.map,
    required this.destination,
    required this.onDestination,
  });
  final MapData map;
  final Place? destination;
  final ValueChanged<Place> onDestination;
  @override
  State<_MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<_MapPage> {
  String _query = '';
  Place? _selected;

  @override
  Widget build(BuildContext context) {
    final matches = widget.map.places
        .where(
          (place) =>
              _query.isEmpty ||
              place.name.toLowerCase().contains(_query.toLowerCase()),
        )
        .take(60)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search mapped Saifee Park places',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        if (_query.isNotEmpty)
          SizedBox(
            height: 118,
            child: ListView.builder(
              itemCount: matches.length,
              itemBuilder: (context, i) => ListTile(
                dense: true,
                title: Text(matches[i].name),
                subtitle: Text(matches[i].category),
                onTap: () {
                  setState(() {
                    _selected = matches[i];
                    _query = '';
                  });
                  widget.onDestination(matches[i]);
                },
              ),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              ParkMap(
                map: widget.map,
                selectedPlace: _selected?.point ?? widget.destination?.point,
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      _selected?.name ??
                          widget.destination?.name ??
                          'Offline map ? ${widget.map.places.length} named places',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 5),
          child: Text(
            '? OpenStreetMap contributors ? Offline extract covers Saifee Park / Marol',
            style: TextStyle(fontSize: 10),
          ),
        ),
      ],
    );
  }
}

class _PlaceSearch extends SearchDelegate<Place?> {
  _PlaceSearch(this.places);
  final List<Place> places;
  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
  ];
  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back),
  );
  @override
  Widget buildResults(BuildContext context) => _results(context);
  @override
  Widget buildSuggestions(BuildContext context) => _results(context);
  Widget _results(BuildContext context) {
    final found = places
        .where((p) => p.name.toLowerCase().contains(query.toLowerCase()))
        .take(80)
        .toList();
    if (found.isEmpty)
      return const Center(
        child: Text('No matching place in the bundled OpenStreetMap data.'),
      );
    return ListView.builder(
      itemCount: found.length,
      itemBuilder: (context, i) => ListTile(
        leading: Icon(
          found[i].isBuilding ? Icons.apartment : Icons.place_outlined,
        ),
        title: Text(found[i].name),
        subtitle: Text(found[i].category),
        onTap: () => close(context, found[i]),
      ),
    );
  }
}
