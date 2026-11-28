import 'package:enablework_plus/widgets/account_gesture_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('moving finger speaks touched text and button once on entry', (
    t,
  ) async {
    final speech = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    const channel = MethodChannel('enablework_plus/tts');
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'speak') speech.add(call.arguments['text'] as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var activations = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountGestureGuide(
            enabled: true,
            readContent: true,
            page: 'Touch',
            child: Row(
              children: [
                const Text('Available jobs'),
                TextButton(
                  onPressed: () => activations++,
                  child: const Text('Find jobs'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final label = t.getCenter(find.text('Available jobs'));
    final button = t.getCenter(find.text('Find jobs'));
    final finger = await t.startGesture(label);
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveTo(button);
    await finger.moveBy(const Offset(2, 0));
    await finger.moveTo(label);
    await t.pump();
    expect(
      speech,
      containsAllInOrder([
        'Find jobs, button. Double tap to activate.',
        'Available jobs',
      ]),
    );
    expect(speech.where((text) => text.startsWith('Find jobs')), hasLength(1));
    expect(activations, 0);
    await finger.up();
    await t.pump(const Duration(milliseconds: 350));
  });
  testWidgets('finger sliding over tabs reads the tab before release', (
    t,
  ) async {
    final opened = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AccountGestureGuide(
            enabled: true,
            page: 'Navigation',
            child: NavigationBar(
              onDestinationSelected: opened.add,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.work), label: 'Jobs'),
                NavigationDestination(
                  icon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final home = t.getCenter(find.byIcon(Icons.home));
    final jobs = t.getCenter(find.byIcon(Icons.work));
    final finger = await t.startGesture(home);
    await finger.moveBy(const Offset(35, 0));
    await finger.moveTo(jobs);
    await t.pump();
    final indicator = find.byKey(const ValueKey('explored tab indicator'));
    expect(t.getRect(indicator).contains(jobs), isTrue);
    final decoration =
        t.widget<Container>(indicator).decoration! as BoxDecoration;
    expect(decoration.color!.a, closeTo(0.12, 0.01));
    expect(t.getCenter(indicator).dx, closeTo(jobs.dx, 1));
    await finger.moveTo(home);
    await t.pump();
    expect(t.getCenter(indicator).dx, closeTo(home.dx, 1));
    await finger.moveTo(jobs);
    await finger.up();
    expect(opened, isEmpty);
    await t.tapAt(home);
    await t.pump(const Duration(milliseconds: 70));
    await t.tapAt(home);
    await t.pumpAndSettle();
    expect(opened, [1]);
  });
  testWidgets('swipes explore, double tap activates, two fingers scroll', (
    t,
  ) async {
    final scroll = ScrollController();
    final calls = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountGestureGuide(
            enabled: true,
            page: 'test',
            scroll: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: List.generate(
                  16,
                  (i) => SizedBox(
                    height: 90,
                    child: TextButton(
                      onPressed: () => calls.add(i),
                      child: Text('Action $i'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> swipe(double dx) async {
      final gesture = await t.startGesture(const Offset(635, 220));
      await gesture.moveBy(Offset(dx / 2, 0));
      await gesture.moveBy(Offset(dx / 2, 0));
      await gesture.up();
      await t.pumpAndSettle();
    }

    await swipe(150);
    expect(find.text('Action 0, button'), findsOneWidget);
    await swipe(150);
    expect(find.text('Action 1, button'), findsOneWidget);
    await swipe(-150);
    expect(find.text('Action 0, button'), findsOneWidget);
    expect(calls, isEmpty);
    const point = Offset(360, 250);
    await t.tapAt(point);
    await t.pump(const Duration(milliseconds: 70));
    await t.tapAt(point);
    await t.pumpAndSettle();
    expect(calls, [0]);
    final a = await t.startGesture(const Offset(180, 440));
    final b = await t.startGesture(const Offset(290, 440));
    for (var step = 0; step < 5; step++) {
      await a.moveBy(const Offset(0, -24));
      await b.moveBy(const Offset(0, -24));
      await t.pump();
    }
    await b.up();
    await a.up();
    await t.pumpAndSettle();
    expect(scroll.offset, greaterThan(40));
    expect(calls, [0]);
    await t.pumpWidget(const SizedBox());
    scroll.dispose();
  });
}
