import 'package:enablework_plus/widgets/app_touch_guide.dart';
import 'package:enablework_plus/widgets/touch_haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'touch rhythms follow the explored section, respect repeat taps and stop in direct touch',
    (t) async {
      final pulses = <Object?>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') pulses.add(call.arguments);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      var opens = 0;
      await t.pumpWidget(
        MaterialApp(
          builder: (_, child) => ValueListenableBuilder<bool>(
            valueListenable: enabled,
            builder: (_, on, _) => AppTouchGuide(enabled: on, child: child!),
          ),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TouchSection.home.region(const Text('Welcome')),
                  TouchSection.jobs.region(
                    TextButton(
                      onPressed: () => opens++,
                      child: const Text('Browse jobs'),
                    ),
                  ),
                  TouchSection.settings.region(const Text('Display options')),
                ],
              ),
            ),
          ),
        ),
      );
      const tick = 'HapticFeedbackType.selectionClick';
      const activation = 'HapticFeedbackType.heavyImpact';
      final home = t.getCenter(find.text('Welcome')),
          jobs = t.getCenter(find.text('Browse jobs'));
      final finger = await t.startGesture(home);
      await t.pump();
      await finger.moveBy(const Offset(1, 0));
      await t.pump();
      expect(pulses, [tick]);
      await finger.moveTo(jobs);
      await t.pump(const Duration(milliseconds: 80));
      expect(pulses, [tick, tick, tick]);
      await finger.up();
      await t.pump(const Duration(milliseconds: 360));
      pulses.clear();
      await t.tapAt(jobs);
      await t.pump(const Duration(milliseconds: 360));
      expect(pulses, [tick, tick]);
      pulses.clear();
      await t.tapAt(jobs);
      await t.pump(const Duration(milliseconds: 55));
      await t.tapAt(jobs);
      await t.pump(const Duration(milliseconds: 100));
      expect(opens, 1);
      expect(pulses.where((p) => p == activation), hasLength(1));
      expect(pulses.last, tick);
      pulses.clear();
      final settings = await t.startGesture(
        t.getCenter(find.text('Display options')),
      );
      await t.pump(const Duration(milliseconds: 80));
      expect(pulses, [tick, tick]);
      final second = await t.startGesture(const Offset(150, 150), pointer: 7);
      await t.pump(const Duration(milliseconds: 200));
      expect(pulses, [tick, tick]);
      await second.up();
      await settings.up();
      enabled.value = false;
      await t.pumpAndSettle();
      pulses.clear();
      await t.tapAt(home);
      await t.pump(const Duration(milliseconds: 350));
      expect(pulses, isEmpty);
    },
  );

  testWidgets(
    'one guide explores pages and modal actions, then restores single taps',
    (t) async {
      var count = 0;
      final enabled = ValueNotifier(true);
      await t.pumpWidget(
        MaterialApp(
          builder: (_, child) => ValueListenableBuilder<bool>(
            valueListenable: enabled,
            builder: (_, value, _) =>
                AppTouchGuide(enabled: value, child: child!),
          ),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: ctx,
                    builder: (dialog) => AlertDialog(
                      actions: [
                        TextButton(
                          onPressed: () {
                            count++;
                            Navigator.pop(dialog);
                          },
                          child: const Text('Confirm'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('Open settings'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> activate(String text) async {
        final p = t.getCenter(find.text(text));
        await t.tapAt(p);
        await t.pump(const Duration(milliseconds: 350));
        await t.pump();
        expect(
          t.getRect(find.byKey(const ValueKey('touch hover'))).contains(p),
          isTrue,
        );
        await t.tapAt(p);
        await t.pump(const Duration(milliseconds: 65));
        await t.tapAt(p);
        await t.pumpAndSettle();
      }

      await activate('Open settings');
      await activate('Confirm');
      expect(count, 1);
      enabled.value = false;
      await t.pumpAndSettle();
      await t.tap(find.text('Open settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Confirm'));
      await t.pumpAndSettle();
      expect(count, 2);
      enabled.dispose();
    },
  );

  testWidgets('a horizontal swipe moves to the next or previous item', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => AppTouchGuide(enabled: true, child: child!),
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: () {},
                  child: const Text('First action'),
                ),
                ElevatedButton(
                  onPressed: () {},
                  child: const Text('Second action'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Swipe right for next, then left for previous, without activating either.
    await t.dragFrom(
      t.getCenter(find.text('First action')),
      const Offset(140, 0),
    );
    await t.pumpAndSettle();

    expect(
      t
          .getRect(find.byKey(const ValueKey('touch hover')))
          .contains(t.getCenter(find.text('Second action'))),
      isTrue,
    );
    await t.dragFrom(
      t.getCenter(find.text('Second action')),
      const Offset(-140, 0),
    );
    await t.pumpAndSettle();
    expect(
      t
          .getRect(find.byKey(const ValueKey('touch hover')))
          .contains(t.getCenter(find.text('First action'))),
      isTrue,
    );
  });

  testWidgets('draws and removes a touch ring for every active finger', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => AppTouchGuide(enabled: true, child: child!),
        home: const Scaffold(body: Center(child: Text('Explore me'))),
      ),
    );
    final first = await t.startGesture(const Offset(120, 160), pointer: 1);
    final second = await t.startGesture(const Offset(220, 260), pointer: 2);
    await t.pump();
    expect(find.byKey(const ValueKey('touch ring 1')), findsOneWidget);
    expect(find.byKey(const ValueKey('touch ring 2')), findsOneWidget);
    await first.up();
    await second.up();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('touch ring 1')), findsNothing);
    expect(find.byKey(const ValueKey('touch ring 2')), findsNothing);
  });
}
