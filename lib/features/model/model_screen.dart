import 'package:flutter/material.dart';
import 'package:interactive_3d/interactive_3d.dart';

class ModelScreen extends StatefulWidget {
  const ModelScreen({super.key});
  @override
  State<ModelScreen> createState() => _ModelScreenState();
}

class _ModelScreenState extends State<ModelScreen> {
  bool _loaded = false;
  String? _error;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      const ListTile(
        title: Text('Saifee Park blockout'),
        subtitle: Text('Bundled 3D model ? rotate and zoom with touch'),
      ),
      Expanded(
        child: Interactive3d(
          key: const ValueKey('bundled-saifee-glb'),
          modelPath: 'public/models/Saifee_Park_Blockout_v2.glb',
          backgroundColor: const Color(0xffe7ecea),
          solidBackgroundColor: const [0.91, 0.94, 0.93, 1],
          defaultZoom: 1.0,
          loadingWidget: const Center(child: CircularProgressIndicator()),
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '3D model could not be loaded.\n$error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          onModelLoaded: () {
            if (mounted)
              setState(() {
                _loaded = true;
                _error = null;
              });
          },
          onModelLoadError: (error, _) {
            if (mounted) setState(() => _error = error.toString());
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(10),
        child: Text(
          _error ??
              (_loaded
                  ? 'Model loaded. Rendering speed depends on device graphics.'
                  : 'Loading the bundled GLB model?'),
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ),
    ],
  );
}
