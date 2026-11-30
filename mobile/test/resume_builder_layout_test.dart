import 'package:enablework_plus/screens/resume_builder_screen.dart';
import 'package:enablework_plus/state/seeker_controller.dart';
import 'package:enablework_plus/theme/app_theme.dart';
import 'package:enablework_plus/utils/preference_text_scaler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/workspace_fakes.dart';

void main() {
  for (final (system, preference, brightness) in [
    (1.0, 1.0, Brightness.light),
    (1.0, 1.35, Brightness.light),
    (2.0, 1.0, Brightness.dark),
    (2.0, 2.0, Brightness.light),
  ]) {
    testWidgets('Builder route at system $system and app $preference', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 760);
      addTearDown(t.view.reset);
      final controller = SeekerController(
        FakeRepository(),
        onPreferences: (_) {},
        onAccessLost: () {},
      );
      addTearDown(controller.dispose);
      await controller.load();
      final theme = AppTheme.forBrightness(brightness);
      final scaler = PreferenceTextScaler(
        TextScaler.linear(system),
        preference,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: scaler),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ResumeBuilderScreen(controller: controller),
                  ),
                ),
                child: const Text('Open builder'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open builder'));
      await t.pumpAndSettle();
      final heading = t.renderObject<RenderParagraph>(
        find.text('Build your accessible resume'),
      );
      final a = heading.text.style!.color!.computeLuminance();
      final b = theme.scaffoldBackgroundColor.computeLuminance();
      expect(
        (a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05)),
        greaterThanOrEqualTo(4.5),
      );
      final intro = find.textContaining('Create a structured resume');
      await t.scrollUntilVisible(
        intro,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      final paragraph = t.renderObject<RenderParagraph>(intro);
      expect(
        paragraph.text.style!.fontSize,
        Theme.of(t.element(intro)).textTheme.bodyMedium!.fontSize,
      );
      expect(paragraph.text.style!.decoration, isNot(TextDecoration.underline));
      expect(paragraph.textScaler.scale(16), scaler.scale(16));
      expect(find.text('FSL guide'), findsOneWidget);
      final input = find.widgetWithText(TextFormField, 'Full name');
      await t.scrollUntilVisible(
        input,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(input);
      await t.enterText(input, 'Resume Test');
      await t.testTextInput.receiveAction(TextInputAction.done);
      final save = find.text('Save resume profile');
      // Drag the page margin so a multiline editor does not consume the gesture.
      for (var i = 0; i < 100 && save.hitTestable().evaluate().isEmpty; i++) {
        await t.dragFrom(const Offset(8, 650), const Offset(0, -400));
        await t.pumpAndSettle();
      }
      expect(save.hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
