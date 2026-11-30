import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:enablework_plus/models/seeker_workspace.dart';
import 'package:enablework_plus/screens/resume_scan_screen.dart';
import 'package:enablework_plus/screens/resumes_screen.dart';
import 'package:enablework_plus/services/resume_scan_repository.dart';
import 'package:enablework_plus/theme/app_theme.dart';

import 'support/workspace_fakes.dart';
import 'workspace_widget_test.dart' show fixture;

class _ResumeRepository extends FakeRepository implements ResumeScanRepository {
  String? current;
  @override
  Future<void> setCurrent(String id) async {
    current = id;
  }

  @override
  Future<ResumeScanResult> scanResume(String resumeId) =>
      throw StateError('Opening the review must not scan automatically.');
}

void main() {
  for (final (width, height, scale) in [
    (393.0, 853.0, 1.0),
    (320.0, 720.0, 2.0),
    (600.0, 900.0, 1.35),
  ]) {
    testWidgets(
      'Profile resume actions and Assistant at width $width, scale $scale',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, height);
        addTearDown(t.view.reset);
        final repo = _ResumeRepository()
          ..value = dummyWorkspace(
            resumes: const [
              ResumeRecord(
                id: 'pdf',
                title: 'My resume',
                status: ResumeStatus.ready,
                sizeBytes: 3072,
                isSubmitted: true,
              ),
            ],
          );
        final shell = fixture(repo, scale: scale) as MaterialApp;
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.forBrightness(Brightness.light),
            home: shell.home,
            builder: shell.builder,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byType(NavigationDestination).at(3));
        await t.pumpAndSettle();
        final manage = find.text('Manage resumes');
        await t.scrollUntilVisible(
          manage.hitTestable(),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(manage);
        await t.pumpAndSettle();
        final screen = find.byType(ResumesScreen);
        final list = find
            .descendant(of: screen, matching: find.byType(ListView))
            .first;
        final assistant = find.byType(FloatingActionButton);
        expect(
          t.getRect(list).bottom,
          lessThanOrEqualTo(t.getRect(assistant).top),
        );
        final viewport = find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first;
        final note = find.text(
          'This version is retained with your submitted applications.',
        );
        await t.scrollUntilVisible(
          note.hitTestable(),
          180,
          scrollable: viewport,
        );
        await t.pumpAndSettle();
        final current = find.widgetWithText(OutlinedButton, 'Make current');
        final review = find.widgetWithText(OutlinedButton, 'Review this PDF');
        final a = t.getRect(current), b = t.getRect(review);
        expect(a.height, greaterThanOrEqualTo(48));
        expect(b.height, greaterThanOrEqualTo(48));
        expect(
          b.left - a.right >= AppSpacing.compact ||
              b.top - a.bottom >= AppSpacing.compact,
          isTrue,
        );
        expect(
          t.getRect(note).top - b.bottom,
          greaterThanOrEqualTo(AppSpacing.compact),
        );
        for (final rect in [a, b, t.getRect(note)]) {
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
        }
        await t.ensureVisible(current);
        await t.pumpAndSettle();
        await t.tap(current);
        await t.pumpAndSettle();
        expect(repo.current, 'pdf');
        await t.ensureVisible(review);
        await t.pumpAndSettle();
        await t.tap(review);
        await t.pumpAndSettle();
        expect(find.byType(ResumeScanScreen), findsOneWidget);
        Navigator.pop(t.element(find.byType(ResumeScanScreen)));
        await t.pumpAndSettle();
        expect(screen, findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
