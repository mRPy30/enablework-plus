import 'dart:async';

import 'package:enablework_plus/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'offline state replaces the app with an accessible retry screen',
    (tester) async {
      final network = StreamController<bool>();
      addTearDown(network.close);
      await tester.pumpWidget(MainApp(connectivity: network.stream));
      network.add(false);
      await tester.pumpAndSettle();
      expect(find.text('No Internet Connection'), findsOneWidget);
      expect(
        find.text('Please check your internet\nconnection and try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      network.add(true);
      await tester.pumpAndSettle();
      expect(find.text('No Internet Connection'), findsNothing);
    },
  );

  testWidgets('Try again rechecks the Android connection state', (
    tester,
  ) async {
    final network = StreamController<bool>();
    addTearDown(network.close);
    await tester.pumpWidget(
      MainApp(connectivity: network.stream, connectionCheck: () async => true),
    );
    network.add(false);
    await tester.pumpAndSettle();
    expect(find.text('No Internet Connection'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No Internet Connection'), findsNothing);
  });
}
