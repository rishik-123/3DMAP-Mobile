import 'package:flutter/material.dart';

class StartupFailureView extends StatelessWidget {
  const StartupFailureView({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'The bundled map could not be loaded.\n$message',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
