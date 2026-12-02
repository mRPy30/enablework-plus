import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:enablework_plus/main.dart';
import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/services/career_repository.dart';
import 'package:enablework_plus/models/seeker_workspace.dart';
import 'package:enablework_plus/screens/dashboard_screen.dart';
import 'package:enablework_plus/screens/start_support_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/workspace_fakes.dart';
import 'workspace_access_test.dart' show FakeSession;

class _CatalogRepository extends FakeRepository implements CareerRepository {
  int reads = 0;
  @override
  Future<List<JobListing>> loadJobs() async {
    reads++;
    if (reads == 1) throw const WorkspaceFailure('Connection unavailable.');
    return [
      JobListing(
        'job',
        'Opening $reads',
        'Company',
        'Muntinlupa',
        'remote',
        'full_time',
        '',
        [],
      ),
    ];
  }

  @override
  Future<List<SeekerApplication>> loadApplications() async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SeekerWorkspace workspace({
  String name = 'UI Test Seeker',
  bool large = false,
  Map<String, int> counts = const {'under_review': 1},
}) => SeekerWorkspace(
  profile: SeekerProfile(
    userId: 'dummy-a',
    updatedAt: 'snapshot',
    fields: {
      'full_name': name,
      'headline': 'Office support trainee',
      'city': 'Quezon City',
    },
  ),
  applicationCounts: counts,
  resumes: [],
  preferences: AccessibilityPreferences(
    preferencesReviewed: true,
    textScale: large ? 2 : 1,
    reduceMotion: large,
    highContrast: large,
  ),
);

Future<void> render(
  WidgetTester t,
  FakeRepository repo, {
  GlobalKey? captureKey,
}) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    RepaintBoundary(
      key: captureKey,
      child: MainApp(service: FakeSession(), repositoryBuilder: (_, _) => repo),
    ),
  );
  await t.pump();
}

Future<void> showLabel(WidgetTester t, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await t.pump();
  }
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(t.element(target.first), alignment: .1);
  await t.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester t, String label) async {
  await showLabel(t, label);
  await t.tap(find.text(label).first);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home and Jobs share a catalog and recover through retry and account refresh',
    (t) async {
      final repo = _CatalogRepository();
      await render(t, repo);
      await t.pumpAndSettle();
      await showLabel(t, 'Latest jobs could not be loaded');
      expect(repo.reads, 1);
      await tapLabel(t, 'Try again');
      await showLabel(t, 'Opening 2');
      await t.tap(find.byType(NavigationDestination).at(1));
      await t.pumpAndSettle();
      await showLabel(t, 'Opening 2');
      expect(repo.reads, 2);
      await t.tap(find.byTooltip('Account options'));
      await t.pumpAndSettle();
      await t.tap(find.text('Refresh your information'));
      await t.pumpAndSettle();
      await t.tap(find.byType(NavigationDestination).first);
      await t.pumpAndSettle();
      await showLabel(t, 'Opening 3');
      expect(repo.reads, 3);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Voice help sits immediately above navigation and clear of the assistant',
    (t) async {
      await render(
        t,
        FakeRepository()
          ..value = dummyWorkspace(
            preferences: const AccessibilityPreferences(
              enabledFeatures: ['voice_guidance'],
              preferencesReviewed: true,
              textScale: 2,
            ),
          ),
      );
      await t.pumpAndSettle();
      final help = t.getRect(find.text('Hear navigation help'));
      final nav = t.getRect(find.byType(NavigationBar));
      expect(help.bottom, lessThanOrEqualTo(nav.top));
      expect(nav.top - help.bottom, lessThan(130));
      expect(
        help.overlaps(t.getRect(find.byTooltip('Open EnableWork+ Assistant'))),
        isFalse,
      );
      final account = t.getCenter(find.byTooltip('Account options'));
      await t.tapAt(account);
      await t.pump(const Duration(milliseconds: 350));
      expect(
        t.getRect(find.byKey(const ValueKey('touch hover'))).contains(account),
        isTrue,
      );
      await t.tapAt(account);
      await t.pump(const Duration(milliseconds: 65));
      await t.tapAt(account);
      await t.pumpAndSettle();
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Refresh your information'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('top bar opens notifications, profile and display controls', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final repo = FakeRepository()..value = workspace(large: true);
    await render(t, repo);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Notifications'));
    await t.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    await t.tap(find.byTooltip('Open profile'));
    await t.pumpAndSettle();
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    await t.tap(find.text('Display and controls'));
    await t.pumpAndSettle();
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    await tapLabel(t, 'On this device');
    await tapLabel(t, 'Larger buttons');
    expect(await StartPreferences.load(), contains(StartSupport.touch));
    expect(repo.preferenceSaves, 0);
    await tapLabel(t, 'Accessibility assessment');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    await showLabel(t, 'Visual');
  });
  for (final (action, destination) in [
    ('Complete profile', 3),
    ('Find jobs', 1),
    ('My applications', 2),
    ('Display and controls', 4),
    ('See all jobs', 1),
    ('See all applications', 2),
  ]) {
    testWidgets('Authenticated Home opens $action', (t) async {
      await render(t, FakeRepository()..value = workspace());
      await t.pumpAndSettle();
      await tapLabel(t, action);
      expect(
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        destination,
      );
    });
  }
  testWidgets(
    'Authenticated career tabs offer no preview or submission actions',
    (t) async {
      await render(t, FakeRepository()..value = workspace(large: true));
      await t.pumpAndSettle();
      await tapLabel(t, 'Find jobs');
      expect(find.text('Listings currently unavailable'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Work arrangement'), findsNothing);
      expect(find.text('View job'), findsNothing);
      expect(find.text('Save application'), findsNothing);
      expect(find.text('Try again'), findsNothing);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      expect(t.takeException(), isNull);

      await t.tap(find.byIcon(Icons.assignment_outlined).last);
      await t.pumpAndSettle();
      expect(find.text('Application history unavailable'), findsOneWidget);
      expect(find.text('No applications yet'), findsNothing);
      expect(find.text('View application'), findsNothing);
      expect(find.text('Save application'), findsNothing);
      expect(find.textContaining('Sample data'), findsNothing);
      expect(find.text('Try again'), findsNothing);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Authenticated resume shortcut opens the actual PDF manager', (
    t,
  ) async {
    await render(t, FakeRepository()..value = workspace());
    await t.pumpAndSettle();
    await tapLabel(t, 'Manage resumes');
    expect(find.text('Choose PDF and upload'), findsOneWidget);
    expect(find.text('Add sample resume'), findsNothing);
  });
  testWidgets('Loading and failed workspace never imply zero applications', (
    t,
  ) async {
    final repo = FakeRepository()..pendingLoad = Completer<SeekerWorkspace>();
    await render(t, repo);
    expect(find.byType(DashboardScreen), findsNothing);
    repo.pendingLoad!.completeError(
      const WorkspaceFailure('Connection unavailable.'),
    );
    await t.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('0 total applications'), findsNothing);
    repo.pendingLoad = null;
    repo.value = workspace(name: '', counts: {});
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    await showLabel(t, 'Welcome back');
    expect(find.text('Welcome back'), findsOneWidget);
    await showLabel(t, '0 total applications');
    expect(find.text('0 total applications'), findsOneWidget);
  });
  testWidgets(
    'Protected Home reflows with seeker text size, contrast and reduced motion',
    (t) async {
      await render(t, FakeRepository()..value = workspace(large: true));
      await t.pumpAndSettle();
      final ctx = t.element(find.byType(DashboardScreen));
      expect(MediaQuery.textScalerOf(ctx).scale(16), 32);
      expect(MediaQuery.disableAnimationsOf(ctx), isTrue);
      for (final label in [
        'Complete profile',
        'Quick actions',
        'Application overview',
        'See all jobs',
      ]) {
        await showLabel(t, label);
        expect(t.takeException(), isNull);
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      }
    },
  );
  testWidgets(
    'main.dart Home uses the loaded seeker, counts and truthful job availability',
    (t) async {
      const folder = String.fromEnvironment('AUTH_HOME_CAPTURE_DIR');
      const fonts = String.fromEnvironment('AUTH_HOME_FONT_DIR');
      if (fonts.isNotEmpty) {
        await t.runAsync(() async {
          for (final (family, files) in [
            ('Roboto', ['roboto-regular.ttf', 'roboto-bold.ttf']),
            ('MaterialIcons', ['materialicons-regular.otf']),
          ]) {
            final loader = FontLoader(family);
            for (final file in files) {
              loader.addFont(
                File('$fonts/$file').readAsBytes().then(ByteData.sublistView),
              );
            }
            await loader.load();
          }
        });
      }
      final key = GlobalKey();
      await render(t, FakeRepository()..value = workspace(), captureKey: key);
      await t.pumpAndSettle();
      Future<void> capture(String name) async {
        if (folder.isEmpty) return;
        final render =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await render.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(folder).create(recursive: true);
            await File('$folder/$name.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      await showLabel(t, 'Welcome, UI Test Seeker');
    expect(find.text('Welcome, UI Test Seeker'), findsOneWidget);
      expect(find.text('Quezon City'), findsOneWidget);
      expect(find.text('50% complete'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_outlined), findsNothing);
      expect(find.textContaining('Sample data'), findsNothing);
      await capture('authenticated-home');
      await showLabel(t, 'Under review: 1');
      expect(find.text('1 total application'), findsOneWidget);
      await showLabel(t, 'See all jobs');
      expect(
        find.text(
          'Explore openings and compare work arrangements, skills and accessibility details.',
        ),
        findsOneWidget,
      );
      expect(find.text('View job details'), findsNothing);
      await capture('authenticated-home-activity');
      await tapLabel(t, 'See all jobs');
      expect(find.text('Listings currently unavailable'), findsOneWidget);
      await capture('authenticated-jobs');
      await t.tap(find.text('Applications').last);
      await t.pumpAndSettle();
      expect(find.text('Application history unavailable'), findsOneWidget);
      await capture('authenticated-applications');
    },
  );
}
