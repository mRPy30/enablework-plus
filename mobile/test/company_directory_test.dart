import 'package:enablework_plus/models/career_preview.dart';
import 'package:enablework_plus/screens/companies_screen.dart';
import 'package:enablework_plus/screens/authenticated_job_flow.dart';
import 'package:enablework_plus/services/career_repository.dart';
import 'package:enablework_plus/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/workspace_fakes.dart';
import 'workspace_widget_test.dart' show fixture;

class DirectoryRepository extends FakeRepository
    implements CareerRepository, CompanyDirectoryRepository {
  static const companies = [
    CompanyListing(
      id: 'a',
      name: 'Cooperative',
      location: 'Muntinlupa',
      description: 'Community services in Alabang.',
    ),
    CompanyListing(id: 'b', name: 'Cooperative', location: 'Pasig'),
  ];
  static const opening = JobListing(
    'job-a',
    'Service Agent',
    'Cooperative',
    'Muntinlupa',
    'onsite',
    'full_time',
    'Respond to customers.',
    [],
  );
  final requestedCompanies = <String>[];
  String? openedJob;
  @override
  Future<List<CompanyListing>> loadCompanies() async => companies;
  @override
  Future<List<JobListing>> loadCompanyJobs(String companyId) async {
    requestedCompanies.add(companyId);
    return companyId == 'a' ? [opening] : [];
  }

  @override
  Future<List<JobListing>> loadJobs() async => [opening];
  @override
  Future<JobListing> loadJob(String id) async {
    openedJob = id;
    return opening;
  }

  @override
  Future<List<SeekerApplication>> loadApplications() async => [];
  @override
  Future<SeekerApplication?> findApplication(String jobId) async => null;
  @override
  Future<SubmissionReceipt> submitApplication(String jobId, String resumeId) =>
      throw UnsupportedError('Read-only directory fixture');
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target.hitTestable(),
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home opens Companies, preserves the location search on back, and opens the exact company job',
    (tester) async {
      final repo = DirectoryRepository();
      await tester.pumpWidget(fixture(repo));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Browse companies'));
      await tester.enterText(find.byType(TextField), 'muntin');
      await tester.pumpAndSettle();
      expect(find.text('1 company'), findsOneWidget);
      await tester.tap(find.text('Cooperative'));
      await tester.pumpAndSettle();
      expect(repo.requestedCompanies, ['a']);
      expect(find.text('Community services in Alabang.'), findsOneWidget);
      await tapVisible(tester, find.text('View job'));
      expect(find.byType(AuthenticatedJobFlow), findsOneWidget);
      expect(repo.openedJob, 'job-a');
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'muntin',
      );
    },
  );

  testWidgets(
    'Jobs also opens the directory and namesakes keep separate vacancies',
    (tester) async {
      final repo = DirectoryRepository();
      await tester.pumpWidget(fixture(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Browse companies'));
      await tester.enterText(find.byType(TextField), 'Pasig');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cooperative'));
      await tester.pumpAndSettle();
      expect(repo.requestedCompanies, ['b']);
      await tester.scrollUntilVisible(
        find.text('This company has no open jobs right now.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Service Agent'), findsNothing);
    },
  );

  testWidgets(
    'directory supports retry, voice search and a clearable empty search at large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('enablework_plus/voice_search');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => 'Muntinlupa');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: CompaniesScreen(
                loadCompanies: () async {
                  if (++attempts == 1) throw StateError('test offline');
                  return DirectoryRepository.companies;
                },
                onOpen: (_) {},
                onAccessLost: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Try again').hitTestable(),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search companies by voice'));
      await tester.pumpAndSettle();
      expect(find.text('1 company'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'no match');
      await tester.pumpAndSettle();
      expect(find.textContaining('No companies match'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear company search'));
      await tester.pumpAndSettle();
      expect(find.text('2 companies'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('decorative gray edges are softer than controls and high contrast stays distinct', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (x > y) ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
    }

    for (final brightness in Brightness.values) {
      for (final highContrast in [false, true]) {
        final theme = AppTheme.forBrightness(
          brightness,
          highContrast: highContrast,
        );
        final colors = theme.colorScheme;
        final edge = colors.outlineVariant;
        for (final gray in [edge, colors.outline]) {
          expect(gray.r, gray.g);
          expect(gray.g, gray.b);
        }
        if (brightness == Brightness.light) {
          expect(edge.r, greaterThanOrEqualTo(0.55));
        }
        expect((theme.cardTheme.shape! as OutlinedBorder).side.color, edge);
        expect(theme.dividerTheme.color, edge);
        expect(
          WidgetStateProperty.resolveAs<BorderSide?>(
            theme.chipTheme.side,
            {},
          )!.color,
          edge,
        );
        expect(
          WidgetStateProperty.resolveAs<BorderSide?>(
            theme.checkboxTheme.side,
            {},
          )!.color,
          colors.outline,
        );
        expect(theme.radioTheme.fillColor!.resolve({}), colors.outline);
        expect(
          theme.inputDecorationTheme.disabledBorder!.borderSide.color,
          edge,
        );
        expect(theme.outlinedButtonTheme.style!.side!.resolve({})!.color, edge);
        expect(
          theme.inputDecorationTheme.enabledBorder!.borderSide.color,
          colors.outline,
        );
        expect(
          theme.inputDecorationTheme.focusedBorder!.borderSide.color,
          colors.primary,
        );
        for (final background in [
          colors.surface,
          theme.scaffoldBackgroundColor,
        ]) {
          expect(
            contrast(edge, background),
            lessThan(contrast(colors.outline, background)),
          );
          expect(contrast(colors.outline, background), greaterThanOrEqualTo(3));
          if (highContrast) {
            expect(contrast(edge, background), greaterThanOrEqualTo(3));
            expect(
              contrast(colors.onSurface, background),
              greaterThanOrEqualTo(7),
            );
          }
        }
      }
    }
  });
}
