import 'package:flutter/material.dart';
import 'package:enablework_plus/screens/jobs_screen.dart';
import 'package:enablework_plus/screens/job_match_screen.dart';
import 'package:enablework_plus/widgets/voice_guidance.dart';
import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/services/job_match_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class FixtureMatcher implements JobMatchRepository {
  int calls = 0;
  @override
  Future<JobMatchResult> matchJob(String id) async {
    calls++;
    return const JobMatchResult(
      summary: 'Fixture summary',
      matchedSkills: ['Excel'],
      skillGaps: ['Data entry'],
      accessibilityConsiderations: ['Ramp'],
    );
  }
}

void main() {
  const job = JobListing(
    '1',
    'Assistant',
    'Office',
    'Manila',
    'onsite',
    'full_time',
    '',
    ['Ramp'],
    requiredSkills: ['Data entry', 'Excel'],
  );
  testWidgets(
    'swipe to Check job fit, double tap once, then start a consented review',
    (t) async {
      final matcher = FixtureMatcher();
      final spoken = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(speechOutput, (call) async {
        if (call.method == 'speak') {
          spoken.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(speechOutput, null));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VoiceScope(
              enabled: true,
              child: Builder(
                builder: (context) => JobDetails(
                  job: job,
                  applied: false,
                  onReview: () {},
                  onMatch: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => JobMatchScreen(
                        jobId: job.id,
                        jobTitle: job.title,
                        repository: matcher,
                        voiceGuide: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> reach(String phrase) async {
        for (int i = 0; i < 40; i++) {
          final gesture = await t.startGesture(const Offset(200, 250));
          await gesture.moveBy(const Offset(80, 0));
          await gesture.moveBy(const Offset(80, 0));
          await gesture.up();
          await t.pumpAndSettle();
          if (spoken.isNotEmpty && spoken.last.contains(phrase)) return;
        }
        fail('Could not focus $phrase. Heard $spoken');
      }

      await reach('Check job fit, button');
      expect(matcher.calls, 0);
      await t.tapAt(const Offset(200, 250));
      await t.pump(const Duration(milliseconds: 70));
      await t.tapAt(const Offset(200, 250));
      await t.pumpAndSettle();
      expect(matcher.calls, 0);
      expect(find.text('Selected job: ${job.title}'), findsOneWidget);
      expect(find.text('Compare profile with job'), findsOneWidget);
      final start = find.widgetWithText(
        FilledButton,
        'Compare profile with job',
      );
      await t.ensureVisible(start);
      final point = t.getCenter(start);
      // The first tap focuses this newly shown action. The following double
      // tap activates the focused action through the in-app guide.
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 400));
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 70));
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(matcher.calls, 1);
      expect(spoken, contains('Reviewing job fit securely. Please wait.'));
      expect(find.text('Fixture summary'), findsOneWidget);
      expect(find.text('Matched skills'), findsOneWidget);
      expect(find.text('Excel'), findsOneWidget);
      expect(find.text('Skills to check'), findsOneWidget);
      expect(find.text('Accessibility considerations'), findsOneWidget);
    },
  );
  test('skills comparison uses stated skills and employer accessibility', () {
    final result = JobMatchResult.compareSkills(job, ['  DATA   entry ']);
    expect(result.skillsOnly, isTrue);
    expect(result.matchedSkills, ['Data entry']);
    expect(result.skillGaps, ['Excel']);
    expect(result.accessibilityConsiderations, ['Ramp']);
  });
  test('empty skills prompt for profile information', () {
    expect(
      JobMatchResult.compareSkills(job, []).summary,
      contains('Add skills'),
    );
  });
  test('AI response retains its own result type', () {
    expect(
      JobMatchResult.fromJson({'fit_summary': 'Example'}).skillsOnly,
      isFalse,
    );
  });
}
