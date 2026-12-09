import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saifee_park_mobile/features/shared/startup_failure_view.dart';

void main() {
  testWidgets('startup failure shows a clear map asset error', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StartupFailureView(message: 'Asset bundle is unavailable.'),
      ),
    );
    expect(
      find.textContaining('The bundled map could not be loaded.'),
      findsOneWidget,
    );
    expect(find.textContaining('Asset bundle is unavailable.'), findsOneWidget);
  });
}
