import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:saifee_park_mobile/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('opens the offline map and primary screens', (tester) async {
    await tester.pumpWidget(const SaifeeParkApp());
    await tester.pump(const Duration(seconds: 2));
    for (
      var i = 0;
      i < 20 && find.text('Offline map').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Saifee Park 3D'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('GPS').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Destination'), findsOneWidget);

    await tester.tap(find.text('Interiors').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Scaffold), findsWidgets);

    await tester.tap(find.text('3D Twin').last);
    await tester.pump(const Duration(seconds: 1));
    for (
      var i = 0;
      i < 40 && find.textContaining('Model loaded.').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.textContaining('Model loaded.'), findsOneWidget);
  });
}
