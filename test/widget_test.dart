import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';

void main() {
  testWidgets('App splash screen shows title and icon', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that the title text is present.
    expect(find.text("WILD'S & SAFETY"), findsOneWidget);
    
    // Verify that the subtitle text is present.
    expect(find.text("Wildlife Sighting & Conflict Prevention"), findsOneWidget);

    // Verify that the pets icon is present.
    expect(find.byIcon(Icons.pets), findsOneWidget);
  });
}
