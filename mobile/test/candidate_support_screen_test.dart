import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/screens/applications_screen.dart';
import 'package:enablework_plus/screens/candidate_support_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Support implements CandidateSupportRepository {
  final calls = <String>[];
  final sent = <CandidateMessage>[];
  final accommodations = <AccommodationRequest>[];
  final appointments = <InterviewAppointment>[];
  bool interviewFailure = false;
  bool sendFailure = false;

  @override
  Future<List<CandidateMessage>> messages(String id) async {
    calls.add('messages/$id');
    return List.of(sent);
  }

  @override
  Future<List<InterviewAppointment>> interviews(String id) async {
    calls.add('interviews/$id');
    if (interviewFailure) throw StateError('Offline');
    return List.of(appointments);
  }

  @override
  Future<List<AccommodationRequest>> requests(String id) async {
    calls.add('requests/$id');
    return List.of(accommodations);
  }

  @override
  Future<void> sendMessage(String id, String body) async {
    calls.add('send/$id');
    if (sendFailure) throw StateError('Offline');
    sent.add(CandidateMessage(body, DateTime(2026), fromAdministrator: false));
  }

  @override
  Future<void> requestAccommodation(
    String id,
    String type,
    String details,
  ) async {
    calls.add('accommodate/$id');
    accommodations.add(AccommodationRequest(type, details, 'requested'));
  }
}

Future<void> openSupport(
  WidgetTester t,
  _Support repo, {
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 760);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ApplicationDetails(
          SeekerApplication(
            const JobListing(
              'j1',
              'Customer Service Agent',
              'Company',
              'Muntinlupa',
              'on_site',
              'full_time',
              'Job',
              [],
            ),
            'Test resume',
            'submitted',
            DateTime(2026),
            id: 'submitted-id',
          ),
          support: repo,
        ),
      ),
    ),
  );
  final button = find.text('Messages, interviews and accommodations');
  await t.scrollUntilVisible(
    button.hitTestable(),
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await t.tap(button);
  await t.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester t, Finder finder) async {
  await t.scrollUntilVisible(
    finder,
    220,
    scrollable: find
        .descendant(
          of: find.byType(CandidateSupportScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'a submitted application opens a titled support page with back and empty states',
    (t) async {
      final repo = _Support();
      await openSupport(t, repo);
      expect(
        find.widgetWithText(AppBar, 'Application support'),
        findsOneWidget,
      );
      await t.scrollUntilVisible(
        find.text('No messages yet.'),
        220,
        scrollable: find
            .descendant(
              of: find.byType(CandidateSupportScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('No interview has been scheduled.'), findsOneWidget);
      expect(find.text('No messages yet.'), findsOneWidget);
      expect(find.text('No accommodation requests yet.'), findsOneWidget);
      expect(
        repo.calls,
        unorderedEquals([
          'messages/submitted-id',
          'interviews/submitted-id',
          'requests/submitted-id',
        ]),
      );
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.byType(ApplicationDetails), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'one failed section retries independently and shows the interview time at large text',
    (t) async {
      final repo = _Support()..interviewFailure = true;
      repo.sent.add(
        CandidateMessage(
          'Bring your resume.',
          DateTime(2026),
          fromAdministrator: true,
        ),
      );
      await openSupport(t, repo, scale: 2);
      await t.scrollUntilVisible(
        find.text('Bring your resume.'),
        220,
        scrollable: find
            .descendant(
              of: find.byType(CandidateSupportScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Bring your resume.'), findsOneWidget);
      expect(find.text('No interview has been scheduled.'), findsNothing);
      repo.interviewFailure = false;
      final time = DateTime(2026, 12, 3, 14, 30);
      repo.appointments.add(
        InterviewAppointment(time.toUtc(), 'Main office', 'scheduled'),
      );
      await t.scrollUntilVisible(
        find.text('Retry interview schedule').hitTestable(),
        -180,
        scrollable: find
            .descendant(
              of: find.byType(CandidateSupportScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.tap(find.text('Retry interview schedule'));
      await t.pumpAndSettle();
      final list = find
          .descendant(
            of: find.byType(CandidateSupportScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = t.state<ScrollableState>(list).position;
      position.jumpTo(0);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.textContaining('Main office'),
        120,
        scrollable: list,
      );
      final context = t.element(find.byType(CandidateSupportScreen));
      final expectedTime = MaterialLocalizations.of(context)
          .formatTimeOfDay(TimeOfDay.fromDateTime(time));
      expect(find.textContaining(expectedTime), findsOneWidget);
      expect(find.textContaining('Main office'), findsOneWidget);
      expect(
        repo.calls.where((c) => c == 'interviews/submitted-id'),
        hasLength(2),
      );
      expect(
        repo.calls.where((c) => c == 'messages/submitted-id'),
        hasLength(1),
      );
      expect(
        repo.calls.where((c) => c == 'requests/submitted-id'),
        hasLength(1),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'failed send retains the draft, successful sends refresh only their own section',
    (t) async {
      final repo = _Support()..sendFailure = true;
      await openSupport(t, repo);
      final message = find.widgetWithText(
        TextField,
        'Write a message to the administrator',
      );
      await t.scrollUntilVisible(
        message,
        220,
        scrollable: find
            .descendant(
              of: find.byType(CandidateSupportScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.enterText(message, ' My test message ');
      await tapVisible(t, find.text('Send message'));
      expect(
        t.widget<TextField>(message).controller!.text,
        ' My test message ',
      );
      expect(repo.sent, isEmpty);
      repo.sendFailure = false;
      await tapVisible(t, find.text('Send message'));
      expect(repo.sent.single.body, 'My test message');
      expect(t.widget<TextField>(message).controller!.text, isEmpty);
      expect(find.text('My test message'), findsOneWidget);
      final request = find.widgetWithText(
        TextField,
        'Describe the accommodation you need',
      );
      await t.ensureVisible(request);
      await t.enterText(request, 'Step-free interview room');
      await tapVisible(t, find.text('Send accommodation request'));
      expect(repo.accommodations.single.details, 'Step-free interview room');
      expect(t.widget<TextField>(request).controller!.text, isEmpty);
      expect(
        repo.calls.where((c) => c == 'interviews/submitted-id'),
        hasLength(1),
      );
      expect(
        repo.calls.where((c) => c == 'messages/submitted-id'),
        hasLength(2),
      );
      expect(
        repo.calls.where((c) => c == 'requests/submitted-id'),
        hasLength(2),
      );
      expect(t.takeException(), isNull);
    },
  );
}
