import 'dart:io';
import 'dart:ui' as ui;

import 'package:enablework_plus/demo/demo_workspace.dart';
import 'package:enablework_plus/main_demo.dart';
import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/screens/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> reveal(WidgetTester t, Finder target) async {
  if (target.evaluate().isEmpty) {
    final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.minScrollExtent);
    await t.pump();
  }
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      260,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(t.element(target.first), alignment: .18);
  await t.pumpAndSettle();
}

Future<void> enterDemo(
  WidgetTester t, {
  GlobalKey? boundary,
  double scale = 1,
  double width = 400,
}) async {
  t.view.physicalSize = Size(width, 860);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(RepaintBoundary(key: boundary, child: const ClientDemo()));
  await t.pumpAndSettle();
  final enter = find.text('Get started');
  await reveal(t, enter);
  await t.tap(enter);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home sorts published jobs, opens the chosen listing and keeps FSL on demand',
    (t) async {
      final data = await DemoWorkspace().load();
      final jobs = ['Writer', 'Teacher', 'Assistant']
          .map(
            (title) => JobListing(
              title,
              title,
              'Company',
              'Muntinlupa',
              'remote',
              'full_time',
              '',
              [],
            ),
          )
          .toList();
      JobListing? opened;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardScreen.authenticated(
              data: data,
              openTab: (_) {},
              openResumes: () {},
              publishedJobs: Future.value(jobs),
              openJob: (job) => opened = job,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          'EnableWork+ guide, Filipino Sign Language greeting: Hello.',
        ),
        findsNothing,
      );
      expect(find.text('Latest jobs').hitTestable(), findsOneWidget);
      await reveal(t, find.text('Play FSL hello'));
      expect(find.text('Play FSL hello'), findsOneWidget);
      await reveal(t, find.text('Latest jobs'));
      expect(find.text('Writer'), findsOneWidget);
      expect(find.text('Assistant'), findsNothing);
      expect(find.text('Sample listing'), findsNothing);
      await t.tap(find.byTooltip('Sort latest jobs'));
      await t.pumpAndSettle();
      await t.tap(find.text('Job title A–Z'));
      await t.pumpAndSettle();
      expect(find.text('Writer'), findsNothing);
      await reveal(t, find.text('View job details').first);
      await t.tap(find.text('View job details').first);
      expect(opened?.title, 'Assistant');
      expect(jobs.first.title, 'Writer');
    },
  );

  for (final (label, tab) in [
    ('Find jobs', 1),
    ('My applications', 2),
    ('Display and controls', 4),
    ('See all jobs', 1),
    ('See all applications', 2),
  ]) {
    testWidgets('Home shortcut "$label" opens its existing tab', (t) async {
      await enterDemo(t);
      final action = find.text(label);
      await reveal(t, action);
      await t.tap(action);
      await t.pumpAndSettle();
      expect(
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        tab,
      );
    });
  }

  testWidgets(
    'Home resume and preview shortcuts open details and return to Home',
    (t) async {
      await enterDemo(t);
      final resumes = find.text('Manage resumes');
      await reveal(t, resumes);
      await t.tap(resumes);
      await t.pumpAndSettle();
      expect(find.text('Sample resumes'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      final details = find.text('View job details');
      await reveal(t, details);
      await t.tap(details.first);
      await t.pumpAndSettle();
      expect(find.text(DemoWorkspace().jobs.first.title), findsOneWidget);
      await reveal(t, find.text('Workplace accessibility'));
      expect(find.text('Workplace accessibility'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
    },
  );

  testWidgets(
    'readiness and statuses reflect the workspace; preview handles missing information',
    (t) async {
      final session = DemoWorkspace();
      final job = session.jobs.first;
      final withoutDetails = JobListing(
        job.id,
        job.title,
        job.company,
        job.city,
        job.arrangement,
        job.employment,
        job.description,
        [],
      );
      Future<void> show(List<JobListing>? jobs) async {
        final data = await session.load();
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DashboardScreen(
                key: UniqueKey(),
                data: data,
                demoJobs: jobs,
                openTab: (_) {},
                openResumes: () {},
                openJob: (_) {},
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await show([]);
      await reveal(t, find.text('Profile readiness'));
      expect(find.text('67% complete'), findsOneWidget);
      expect(find.text('AR'), findsOneWidget);
      await reveal(t, find.text('No sample listings available.'));
      await reveal(t, find.text('0 total applications'));
      expect(
        find.text('Your saved applications will appear here.'),
        findsOneWidget,
      );
      session.savePreview(job, 'sample');
      await show([withoutDetails]);
      await reveal(t, find.text('Workplace accessibility: Not provided'));
      expect(find.text('Sample listing'), findsOneWidget);
      await reveal(t, find.text('Submitted: 1'));
      expect(find.text('1 total application'), findsOneWidget);
      await show(null);
      await reveal(
        t,
        find.text(
          'Explore openings and compare work arrangements, skills and accessibility details.',
        ),
      );
      expect(find.text('Sample listing'), findsNothing);
    },
  );

  testWidgets(
    '360-wide Home reflows at double text size with accessible actions',
    (t) async {
      await enterDemo(t, width: 360, scale: 2);
      expect(find.text('Latest jobs').hitTestable(), findsOneWidget);
      expect(find.text('Search jobs, companies or skills').hitTestable(), findsOneWidget);
      await reveal(t, find.text('Hello, Alex!'));
      for (final label in [
        'Latest jobs',
        'Profile readiness',
        'Quick actions',
        'Manage resumes',
        'See all applications',
      ]) {
        await reveal(t, find.text(label));
        expect(t.takeException(), isNull);
      }
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    },
  );

  testWidgets('Home renders branded demo previews using the existing jobs', (
    t,
  ) async {
    const out = String.fromEnvironment('DASHBOARD_CAPTURE_DIR');
    const fonts = String.fromEnvironment('DASHBOARD_FONT_DIR');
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
    await enterDemo(t, boundary: key);
    Future<void> capture(String name) async {
      if (out.isEmpty) return;
      final render =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await t.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(out).create(recursive: true);
          await File('$out/$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    await capture('home');
    await reveal(t, find.text('Latest jobs'));
    final featuredJob = DemoWorkspace().jobs.first;
    expect(find.text(featuredJob.title), findsOneWidget);
    expect(
      find.text(featuredJob.company),
      findsOneWidget,
    );
    expect(find.text('${featuredJob.city} · Hybrid · Full-time'), findsOneWidget);
    expect(find.text('Sample listing'), findsWidgets);
    await capture('opportunities');
    await reveal(t, find.text('See all applications'));
    expect(find.text(DemoWorkspace().jobs[2].title), findsNothing);
    expect(find.text('0 total applications'), findsOneWidget);
    await capture('applications');
  });
}
