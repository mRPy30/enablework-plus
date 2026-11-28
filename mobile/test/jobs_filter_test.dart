import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/screens/jobs_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('city filter narrows jobs and clear restores all openings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobsScreen.authenticated(
            loadJobs: () async => const [
              JobListing(
                'muntinlupa',
                'Muntinlupa support role',
                'Example office',
                'Muntinlupa',
                'onsite',
                'full_time',
                '',
                [],
              ),
              JobListing(
                'pasig',
                'Pasig support role',
                'Example office',
                'Pasig',
                'remote',
                'full_time',
                '',
                [],
              ),
            ],
            onOpen: (_) {},
            onAccessLost: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Work arrangement'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Muntinlupa'));
    await tester.pumpAndSettle();

    expect(find.text('Muntinlupa support role'), findsOneWidget);
    expect(find.text('Pasig support role'), findsNothing);
    expect(find.text('1 opening'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'not present');
    await tester.pumpAndSettle();
    expect(find.text('No matching jobs'), findsOneWidget);
    final clear = find.widgetWithText(TextButton, 'Clear search and filters');
    await tester.scrollUntilVisible(
      clear,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.text('2 openings'), findsOneWidget);
  });
}
