import 'package:enablework_plus/widgets/app_touch_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('one guide explores pages and modal actions, then restores single taps', (t) async {
    var count = 0;
    final enabled = ValueNotifier(true);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => ValueListenableBuilder<bool>(valueListenable: enabled,
        builder: (_, value, _) => AppTouchGuide(enabled: value, child: child!)),
      home: Scaffold(body: Builder(builder: (ctx) => Center(child: ElevatedButton(
        onPressed: () => showDialog<void>(context: ctx, builder: (dialog) => AlertDialog(
          actions: [TextButton(onPressed: () { count++; Navigator.pop(dialog); }, child: const Text('Confirm'))],
        )), child: const Text('Open settings'),
      )))),
    ));
    Future<void> activate(String text) async {
      final p = t.getCenter(find.text(text));
      await t.tapAt(p);
      await t.pump(const Duration(milliseconds: 350));
      await t.pump();
      expect(t.getRect(find.byKey(const ValueKey('touch hover'))).contains(p), isTrue);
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
  });

  testWidgets('a horizontal swipe moves to the next or previous item', (t) async {
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => AppTouchGuide(enabled: true, child: child!),
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton(onPressed: () {}, child: const Text('First action')),
              ElevatedButton(onPressed: () {}, child: const Text('Second action')),
            ],
          ),
        ),
      ),
    ));

    // A left swipe starts on a button. It must still navigate to the next
    // semantic item instead of treating the gesture as a touch exploration.
    await t.dragFrom(t.getCenter(find.text('First action')), const Offset(-140, 0));
    await t.pumpAndSettle();

    expect(
      t.getRect(find.byKey(const ValueKey('touch hover')))
          .contains(t.getCenter(find.text('Second action'))),
      isTrue,
    );
  });
}
