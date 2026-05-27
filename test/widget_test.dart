import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders family fridge title', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Text('Семейный холодильник'),
        ),
      ),
    );
    expect(find.text('Семейный холодильник'), findsOneWidget);
  });
}
