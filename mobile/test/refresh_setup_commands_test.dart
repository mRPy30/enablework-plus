import 'dart:async';

import 'package:enablework_plus/main.dart';
import 'package:enablework_plus/screens/start_support_screen.dart';
import 'package:enablework_plus/widgets/data_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('spoken settings persist through spoken continue', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    final answers = ['larger text', 'touch exploration', 'continue'].iterator;
    const mic = MethodChannel('enablework_plus/voice_search');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(mic, (_) async {
      answers.moveNext();
      return answers.current;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(mic, null));
    await t.pumpWidget(const MainApp(deviceSupport: true));
    await t.tap(find.text('Yes, modify display and actions'));
    await t.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      final b = t.widget<TextButton>(
        find.widgetWithText(TextButton, 'Read these options aloud'),
      );
      expect(b.onPressed, isNotNull);
      final cmd = t.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Voice command'),
      );
      cmd.onPressed!();
      await t.pumpAndSettle();
    }
    expect(await StartPreferences.load(), {
      StartSupport.reading,
      StartSupport.explore,
    });
    expect(find.byType(StartSupportScreen), findsNothing);
  });
  testWidgets(
    'Jobs pull works without a visible button and coalesces repeated refreshes',
    (t) async {
      final platform = t.binding.defaultBinaryMessenger;
      var pulses = 0;
      platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') pulses++;
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final request = Completer<String>();
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DataRefresh(
              label: 'Jobs',
              showRefreshButton: false,
              reload: () {
                calls++;
                return request.future;
              },
              child: ListView(children: const [Text('One job')]),
            ),
          ),
        ),
      );
      await t.timedDragFrom(
        const Offset(120, 100),
        const Offset(0, 440),
        const Duration(milliseconds: 600),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      expect(pulses, 1);
      expect(calls, 1);
      expect(find.text('Refresh jobs'), findsNothing);
      t.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
      await t.pump();
      expect(pulses, 1);
      expect(calls, 1);
      request.complete('Jobs updated.');
      await t.pumpAndSettle();
      expect(find.text('Jobs updated.'), findsOneWidget);
    },
  );
  testWidgets('failed refresh offers retry and voice-off stays silent', (
    t,
  ) async {
    final messenger = t.binding.defaultBinaryMessenger;
    final spoken = <MethodCall>[];
    const speech = MethodChannel('enablework_plus/tts');
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(speech, (call) async {
      spoken.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(speech, null);
    });
    var attempts = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DataRefresh(
            label: 'Jobs',
            reload: () async {
              if (++attempts == 1) throw StateError('offline');
              return 'No job listings are currently available.';
            },
            child: ListView(),
          ),
        ),
      ),
    );
    await t.tap(find.text('Refresh jobs'));
    await t.pumpAndSettle();
    expect(find.text('Unable to refresh. Please try again.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(find.text('Refresh jobs'));
    await t.pumpAndSettle();
    expect(
      find.text('No job listings are currently available.'),
      findsOneWidget,
    );
    expect(spoken, isEmpty);
  });
}
