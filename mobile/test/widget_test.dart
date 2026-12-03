import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goasplit/core/theme/goa_theme.dart';
import 'package:goasplit/widgets/goa_widgets.dart';

void main() {
  testWidgets('Goa widgets render properly in light and dark themes',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: GoaTheme.buildLight(),
        darkTheme: GoaTheme.buildDark(),
        home: const Scaffold(
          body: Column(
            children: [
              GoaBadge(label: 'Active', tone: GoaBadgeTone.success),
              GoaCard(
                child: Text('Goa Trip 2026'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Goa Trip 2026'), findsOneWidget);
  });
}
