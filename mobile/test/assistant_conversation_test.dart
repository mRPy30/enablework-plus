import 'package:enablework_plus/widgets/ai_assistant_sheet.dart';
import 'package:enablework_plus/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 600.0]) {
    testWidgets(
      'Assistant guidance and actions fit ${width}px with enlarged text',
      (tester) async {
        tester.view.physicalSize = Size(width, 720);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        var opened = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.forBrightness(
              Brightness.dark,
              highContrast: true,
              largerControls: true,
            ),
            home: Scaffold(
              body: AiAssistantSheet(
                onScanResume: () => opened = true,
                onFindMatch: () {},
                onBuildResume: () {},
                onAccessibility: () {},
                onSignLanguage: () {},
                matchingAvailable: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('EnableWork+ Assistant'), findsOneWidget);
        final scan = find.text('Review my resume PDF');
        await tester.scrollUntilVisible(
          scan.hitTestable(),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(scan.hitTestable());
        expect(opened, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'spoken question gets a visible and spoken answer; sige opens the suggested tool',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const mic = MethodChannel('enablework_plus/voice_search');
      const tts = MethodChannel('enablework_plus/tts');
      var question = 'Paano mag scan ng resume?';
      var spokenReply = '';
      var opened = 0;
      var jobsOpened = 0;
      messenger.setMockMethodCallHandler(mic, (call) async => question);
      messenger.setMockMethodCallHandler(tts, (call) async {
        if (call.method == 'speak')
          spokenReply = call.arguments['text'] as String;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(mic, null);
        messenger.setMockMethodCallHandler(tts, null);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiAssistantSheet(
              onScanResume: () => opened++,
              onFindMatch: () => jobsOpened++,
              onBuildResume: () {},
              onAccessibility: () {},
              onSignLanguage: () {},
              matchingAvailable: true,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Talk to Assistant'));
      await tester.pumpAndSettle();
      expect(spokenReply, contains('Manage resumes'));
      expect(find.text(spokenReply), findsOneWidget);
      expect(opened, 0);
      question = 'paano';
      await tester.tap(find.text('Talk to Assistant'));
      await tester.pumpAndSettle();
      expect(spokenReply, contains('Open resumes'));
      question = 'sige';
      await tester.tap(find.text('Talk to Assistant'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      question = 'AI skills review';
      await tester.tap(find.text('Talk to Assistant'));
      await tester.pumpAndSettle();
      expect(spokenReply, contains('Check job fit'));
      question = 'sige';
      await tester.tap(find.text('Talk to Assistant'));
      await tester.pumpAndSettle();
      expect(jobsOpened, 1);
      expect(opened, 1);
    },
  );
}
