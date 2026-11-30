import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/models/seeker_workspace.dart';
import 'package:enablework_plus/services/career_repository.dart';
import 'package:enablework_plus/widgets/voice_guidance.dart';

import 'package:enablework_plus/widgets/app_touch_guide.dart';

import 'company_directory_test.dart' show tapVisible;
import 'notification_navigation_test.dart' show InboxRepository;
import 'support/workspace_fakes.dart';
import 'workspace_widget_test.dart' show fixture;

class SubmissionRepository extends InboxRepository {
  final gate = Completer<SubmissionReceipt>();
  int sends = 0;
  @override
  Future<SubmissionReceipt> submitApplication(String jobId, String resumeId) {
    sends++;
    return gate.future;
  }
}

void main() {
  for (final scenario in [
    'voice',
    'silent',
    'failed',
    'existing',
    'rejected',
  ]) {
    testWidgets('submission receipt: $scenario', (tester) async {
      final repo = SubmissionRepository();
      repo.value = dummyWorkspace(
        resumes: const [
          ResumeRecord(
            id: 'resume',
            title: 'My PDF',
            status: ResumeStatus.ready,
            isCurrent: true,
          ),
        ],
        preferences: AccessibilityPreferences(
          preferencesReviewed: true,
          enabledFeatures: [if (scenario == 'voice') 'voice_guidance'],
        ),
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      const sound = MethodChannel('enablework_plus/application_feedback');
      final spoken = <String>[];
      var sounds = 0, impacts = 0;
      messenger.setMockMethodCallHandler(sound, (_) async {
        sounds++;
        return null;
      });
      messenger.setMockMethodCallHandler(speechOutput, (call) async {
        if (call.method == 'speak')
          spoken.add(call.arguments['text'] as String);
        return null;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate' &&
            call.arguments == 'HapticFeedbackType.lightImpact')
          impacts++;
        return null;
      });
      addTearDown(() {
        for (final channel in [sound, speechOutput, SystemChannels.platform]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AppTouchGuide(enabled: false, child: fixture(repo)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('View job'));
      await tapVisible(tester, find.text('Review application'));
      final submit = find.widgetWithText(FilledButton, 'Submit application');
      await tester.scrollUntilVisible(
        submit.hitTestable(),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final press = tester.widget<FilledButton>(submit).onPressed!;
      press();
      press();
      await tester.pump();
      expect(repo.sends, 1);
      expect(sounds, 0);
      expect(impacts, 0);
      if (scenario == 'failed') {
        repo.gate.completeError(const WorkspaceFailure('Please try again.'));
      } else {
        repo.gate.complete((
          application: SeekerApplication(
            InboxRepository.vacancy,
            'My PDF',
            scenario == 'rejected' ? 'rejected' : 'submitted',
            DateTime(2026),
            id: 'app',
          ),
          newlySubmitted: scenario != 'existing',
        ));
      }
      await tester.pumpAndSettle();
      final success = scenario == 'voice' || scenario == 'silent';
      expect(sounds, success ? 1 : 0);
      expect(impacts, success ? 1 : 0);
      expect(
        spoken.where(
          (s) => s.startsWith('Your application has been submitted'),
        ),
        hasLength(scenario == 'voice' ? 1 : 0),
      );
      if (success) {
        expect(
          find.bySemanticsLabel('Application submitted successfully!'),
          findsOneWidget,
        );
        expect(
          find.text('Customer Service Agent at Test Company'),
          findsOneWidget,
        );
        await tester.tap(find.text('View My Applications'));
        await tester.pumpAndSettle();
        expect(find.text('Your applications'), findsOneWidget);
        expect(sounds, 1);
      } else if (scenario == 'failed') {
        expect(find.text('Please try again.'), findsOneWidget);
        expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      }
    });
  }
}
