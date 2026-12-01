import 'package:enablework_plus/main.dart';
import 'package:enablework_plus/screens/start_support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'startup listens hands-free after five seconds and the spoken prompt',
    (tester) async {
      const speech = MethodChannel('enablework_plus/tts');
      const voice = MethodChannel('enablework_plus/voice_search');
      final messenger = tester.binding.defaultBinaryMessenger;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var speaking = true;
      var listens = 0;
      var modified = false;
      messenger.setMockMethodCallHandler(
        speech,
        (call) async => call.method == 'isSpeaking' ? speaking : null,
      );
      messenger.setMockMethodCallHandler(voice, (call) async {
        listens++;
        return 'yes';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(speech, null);
        messenger.setMockMethodCallHandler(voice, null);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: StartDisplayPrompt(
            onModify: () => modified = true,
            onContinue: () {},
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 4));
      expect(listens, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(listens, 0);
      speaking = false;
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(listens, 1);
      expect(modified, isTrue);
    },
  );
  testWidgets('Yes announces setup once and allows replay', (tester) async {
    const speech = MethodChannel('enablework_plus/tts');
    final calls = <bool>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(speech, (call) async {
      if (call.method == 'speak' &&
          (call.arguments['text'] as String).startsWith('How would you like')) {
        calls.add(call.arguments['automatic'] == true);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
    await tester.pumpWidget(const MainApp(deviceSupport: true));
    expect(calls, isEmpty);
    await tester.tap(find.text('Yes, modify display and actions'));
    await tester.pumpAndSettle();
    expect(calls, [true]);
    final replay = find.text('Read these options aloud');
    await tester.ensureVisible(replay);
    await tester.tap(replay);
    await tester.pump();
    expect(calls, [true, false]);
  });
  testWidgets('FSL resources open before sign-in and back returns to setup', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp(deviceSupport: true));
    await tester.tap(find.text('Yes, modify display and actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filipino Sign Language resources'));
    await tester.pumpAndSettle();
    expect(find.text('Watch greetings in FSL'), findsOneWidget);
    expect(find.text('Look up a sign'), findsOneWidget);
    expect(find.text('Practice a sign on camera'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Welcome to EnableWork+'), findsOneWidget);
  });
  testWidgets('first launch previews and remembers multiple supports', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const MainApp(deviceSupport: true));
    await tester.tap(find.text('Yes, modify display and actions'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Larger text and stronger contrast').hitTestable(),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    final tiles = find.byType(SwitchListTile);
    for (var i = 1; i < tiles.evaluate().length; i++) {
      expect(
        tester.getRect(tiles.at(i)).top -
            tester.getRect(tiles.at(i - 1)).bottom,
        greaterThanOrEqualTo(12),
      );
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Larger text and stronger contrast'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(StartSupportScreen));
    expect(MediaQuery.textScalerOf(context).scale(20), greaterThan(20));
    await tester.scrollUntilVisible(
      find.text('Reduce animations').hitTestable(),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Reduce animations'));
    await tester.pumpAndSettle();
    expect(MediaQuery.disableAnimationsOf(context), isTrue);
    await tester.scrollUntilVisible(
      find.text('Continue').hitTestable(),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final saved = await StartPreferences.load();
    expect(saved, {StartSupport.reading, StartSupport.calm});
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MainApp(deviceSupport: true, initialSupport: saved),
    );
    await tester.scrollUntilVisible(
      find.text('No, continue to EnableWork+'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('No, continue to EnableWork+'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to EnableWork+'), findsNothing);
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('Display and controls')))
          .scale(20),
      greaterThan(20),
    );
    await tester.tap(find.text('Display and controls'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to EnableWork+'), findsOneWidget);
  });
}
