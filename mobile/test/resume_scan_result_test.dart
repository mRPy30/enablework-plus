import 'package:enablework_plus/screens/resume_scan_screen.dart';
import 'package:enablework_plus/services/resume_scan_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Scanner implements ResumeScanRepository {
  int calls = 0;
  @override
  Future<ResumeScanResult> scanResume(String resumeId) async {
    if (++calls == 1) throw scanRequestFailure(429, {});
    return const ResumeScanResult(
      strengths: ['Clear summary'],
      missingSections: [],
      skills: ['Customer service'],
      readabilityNotes: [],
      accessibilityNotes: [],
    );
  }
}

void main() {
  testWidgets(
    'a usage limit is readable, retry displays real findings, and Back returns to resumes',
    (t) async {
      final repo = _Scanner();
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ResumeScanScreen(
                      resumeId: 'test',
                      resumeTitle: 'Support CV',
                      repository: repo,
                    ),
                  ),
                ),
                child: const Text('Scan this resume'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Scan this resume'));
      await t.pumpAndSettle();
      expect(repo.calls, 0);
      expect(find.text('Selected resume: Support CV'), findsOneWidget);
      expect(find.text('Scan this PDF'), findsOneWidget);
      final start = find.widgetWithText(FilledButton, 'Scan this PDF');
      await t.ensureVisible(start);
      await t.tap(start);
      await t.pumpAndSettle();
      expect(find.textContaining('usage limit'), findsOneWidget);
      await t.ensureVisible(find.text('Try again'));
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(repo.calls, 2);
      expect(find.text('Clear summary'), findsOneWidget);
      expect(find.text('Customer service'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('Scan this resume'), findsOneWidget);
    },
  );
  test('quota guidance and malformed results', () {
    expect(
      scanRequestFailure(503, {'code': 'scanner_quota_exhausted'}).message,
      contains('administrator'),
    );
    expect(() => ResumeScanResult.fromJson({}), throwsA(isA<Exception>()));
  });
}
