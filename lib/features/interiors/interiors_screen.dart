import 'dart:io';
import 'package:flutter/material.dart';
import 'package:interactive_3d/interactive_3d.dart';
import 'package:video_player/video_player.dart';
import '../../core/storage/local_model_server.dart';
import '../../data/models/interior.dart';
import '../../data/repositories/interior_repository.dart';

class InteriorsScreen extends StatefulWidget {
  const InteriorsScreen({super.key, required this.repository});
  final InteriorRepository repository;
  @override
  State<InteriorsScreen> createState() => _InteriorsScreenState();
}

class _InteriorsScreenState extends State<InteriorsScreen> {
  late Future<InteriorListResult> _future;
  final _query = TextEditingController();
  String _filter = '';
  @override
  void initState() {
    super.initState();
    _future = widget.repository.list();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _future = widget.repository.list(refresh: true));
    await _future;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _query,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Filter buildings or floors',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _filter = v.toLowerCase()),
        ),
      ),
      Expanded(
        child: FutureBuilder<InteriorListResult>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            if (!snapshot.hasData)
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Interior library could not be loaded.'),
                      const SizedBox(height: 8),
                      Text(
                        '${snapshot.error ?? 'Check the backend URL and connection.'}',
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            final result = snapshot.data!;
            final items = result.items
                .where(
                  (v) => '${v.buildingName} ${v.floorLabel}'
                      .toLowerCase()
                      .contains(_filter),
                )
                .toList();
            if (items.isEmpty)
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  children: [
                    if (result.message != null)
                      ListTile(title: Text(result.message!)),
                    const SizedBox(height: 100),
                    const Center(child: Text('No interior records available.')),
                  ],
                ),
              );
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                children: [
                  if (result.isCached || result.message != null)
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(
                        result.message ?? 'Showing saved interior records.',
                      ),
                    ),
                  for (final record in items)
                    _InteriorTile(
                      record: record,
                      repository: widget.repository,
                    ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Interior scans and videos appear after they are uploaded to the project backend. The mobile app has read-only access.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

class _InteriorTile extends StatelessWidget {
  const _InteriorTile({required this.record, required this.repository});
  final InteriorRecord record;
  final InteriorRepository repository;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    child: ExpansionTile(
      leading: const Icon(Icons.apartment),
      title: Text(record.buildingName),
      subtitle: Text('${record.floorLabel} | ${record.rooms.length} rooms'),
      children: [
        for (final room in record.rooms)
          ListTile(
            dense: true,
            leading: const Icon(Icons.meeting_room_outlined),
            title: Text(
              (room['name'] ?? room['label'] ?? room['type'] ?? 'Room')
                  .toString(),
            ),
            subtitle: room['area'] != null
                ? Text('Area: ${room['area']}')
                : null,
          ),
        if (record.model != null)
          ListTile(
            leading: const Icon(Icons.view_in_ar),
            title: const Text('Open 3D floor model'),
            subtitle: Text(
              record.model!.bytes > 0
                  ? '${(record.model!.bytes / (1024 * 1024)).toStringAsFixed(1)} MB | saved on this device after download'
                  : '3D model',
            ),
            onTap: () => _openModel(context),
          ),
        if (record.video != null)
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: const Text('Play walkthrough video'),
            onTap: () => _playVideo(context),
          ),
      ],
    ),
  );
  Future<void> _openModel(BuildContext context) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final file = await repository.modelFile(record);
      final server = LocalModelServer();
      final url = await server.start(file);
      if (!context.mounted) {
        await server.close();
        return;
      }
      Navigator.of(context).pop();
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _DownloadedModelPage(
            file: file,
            url: url,
            server: server,
            title: '${record.buildingName} ? ${record.floorLabel}',
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open this model: $error')),
        );
      }
    }
  }

  Future<void> _playVideo(BuildContext context) async {
    final asset = record.video;
    if (asset == null) return;
    try {
      final uri = repository.api.interiorFileUri(record, asset);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _VideoPage(
            uri: uri,
            title: '${record.buildingName} ? ${record.floorLabel}',
          ),
        ),
      );
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Video unavailable: $error')));
    }
  }
}

class _DownloadedModelPage extends StatefulWidget {
  const _DownloadedModelPage({
    required this.file,
    required this.url,
    required this.server,
    required this.title,
  });
  final File file;
  final String url;
  final LocalModelServer server;
  final String title;
  @override
  State<_DownloadedModelPage> createState() => _DownloadedModelPageState();
}

class _DownloadedModelPageState extends State<_DownloadedModelPage> {
  @override
  void dispose() {
    widget.server.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Interactive3d(
      key: ValueKey(widget.file.path),
      modelUrl: widget.url,
      backgroundColor: const Color(0xffe7ecea),
      solidBackgroundColor: const [0.91, 0.94, 0.93, 1],
      loadingWidget: const Center(child: CircularProgressIndicator()),
      errorBuilder: (context, error) => Center(
        child: Text(
          'Could not load this model.\n$error',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

class _VideoPage extends StatefulWidget {
  const _VideoPage({required this.uri, required this.title});
  final Uri uri;
  final String title;
  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  // Initialized using the platform video plugin only when a video record exists.
  dynamic _controller;
  String? _error;
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      // Avoid coupling layout to network until the user opens a video.
      final plugin = await Future<dynamic>.value(null);
      if (plugin != null) _controller = plugin;
      // video_player is imported below via a typed helper to keep startup light.
      await _initVideoPlayer();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _initVideoPlayer() async {
    final c = VideoPlayerController.networkUrl(widget.uri);
    await c.initialize();
    await c.play();
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() => _controller = c);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Center(
      child: _error != null
          ? Text(
              'Video could not be played.\n$_error',
              textAlign: TextAlign.center,
            )
          : _controller != null && _controller!.value.isInitialized
          ? AspectRatio(
              aspectRatio: _controller!.value.aspectRatio,
              child: VideoPlayer(_controller!),
            )
          : const CircularProgressIndicator(),
    ),
  );
}
