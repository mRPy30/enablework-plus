import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/screens/applications_screen.dart';
import 'package:enablework_plus/services/career_repository.dart';
import 'package:enablework_plus/services/notification_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/workspace_fakes.dart';
import 'workspace_widget_test.dart' show fixture;

class InboxRepository extends FakeRepository
    implements CareerRepository, NotificationRepository {
  static const vacancy = JobListing(
    'job',
    'Customer Service Agent',
    'Test Company',
    'Muntinlupa',
    'onsite',
    'full_time',
    'Communicate with customers.',
    [],
  );
  final read = <String>[];
  bool applicationAvailable = true;
  @override
  Stream<List<SeekerNotification>> watchNotifications() => Stream.value([
    SeekerNotification(
      id: 'update',
      kind: 'application_status',
      title: 'Application update',
      message: 'An application changed.',
      createdAt: DateTime(2026),
      applicationId: 'target',
    ),
  ]);
  @override
  Future<void> markNotificationRead(String notificationId) async {
    read.add(notificationId);
  }

  @override
  Future<List<SeekerApplication>> loadApplications() async => [
    SeekerApplication(
      vacancy,
      'Other resume',
      'submitted',
      DateTime(2026),
      id: 'other',
    ),
    if (applicationAvailable)
      SeekerApplication(
        vacancy,
        'Updated resume',
        'under_review',
        DateTime(2026),
        id: 'target',
      ),
  ];
  @override
  Future<List<JobListing>> loadJobs() async => [vacancy];
  @override
  Future<JobListing> loadJob(String id) async => vacancy;
  @override
  Future<SeekerApplication?> findApplication(String jobId) async => null;
  @override
  Future<SubmissionReceipt> submitApplication(String jobId, String resumeId) =>
      throw UnsupportedError('read-only fixture');
}

Future<void> openNotification(WidgetTester tester, InboxRepository repo) async {
  await tester.pumpWidget(fixture(repo));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Notifications'));
  await tester.pumpAndSettle();
  final update = find.text('Application update');
  await tester.ensureVisible(update);
  await tester.tap(update);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'application notification opens its own application and marks it read',
    (tester) async {
      final repo = InboxRepository();
      await openNotification(tester, repo);
      final details = tester.widget<ApplicationDetails>(
        find.byType(ApplicationDetails),
      );
      expect(details.application.id, 'target');
      expect(repo.read, ['update']);
    },
  );
  testWidgets(
    'unavailable application leaves the notification unread and the inbox open',
    (tester) async {
      final repo = InboxRepository()..applicationAvailable = false;
      await openNotification(tester, repo);
      expect(
        find.text('Could not open this notification. Try again.'),
        findsOneWidget,
      );
      expect(find.text('Application update'), findsOneWidget);
      expect(repo.read, isEmpty);
    },
  );
}
