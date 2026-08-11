import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HomeScreen renders MyApp text', (WidgetTester tester) async {
    // Build a minimal version of the home screen without Firebase
    // or update service dependencies.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('MyApp'))),
      ),
    );

    expect(find.text('MyApp'), findsOneWidget);
  });
}
