import 'package:enablework_admin/screens/admin_live_panel.dart';
import 'package:enablework_admin/services/admin_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRepository implements AdminDataSource {
  bool fail = false;
  @override
  Future<void> editSeeker(String id, String name, String phone) async {
    seekers.singleWhere((r) => r['id'] == id).addAll({
      'full_name': name,
      'phone': phone,
    });
  }

  @override
  Future<String> createAccount(
    String name,
    String email, {
    String? companyId,
  }) async => 'Account created.';

  final seekers = <Map<String, dynamic>>[];
  @override
  Future<void> setSeekerStatus(String id, String status) async {
    seekers.singleWhere((row) => row['id'] == id)['account_status'] = status;
  }

  final companies = <Map<String, dynamic>>[];
  @override
  Future<void> saveCompany({
    String? id,
    required String name,
    required String city,
    required String province,
  }) async {
    if (fail) throw StateError('private database detail');
    final row = {
      'id': id ?? 'first',
      'company_name': name,
      'city': city,
      'province': province,
      'is_active': true,
    };
    if (id == null) {
      companies.add(row);
    } else {
      companies[companies.indexWhere((c) => c['id'] == id)] = row;
    }
  }

  @override
  Future<Map<String, int>> counts() async => {'PWD job seekers': 0};
  @override
  Future<List<Map<String, dynamic>>> records(String section, int page) async {
    if (fail) throw StateError('private database detail');
    return section == 'companies'
        ? companies
        : section == 'seekers'
        ? seekers
        : [];
  }
}

void main() {
  testWidgets(
    'employer creation confirms the company and next step until dismissed',
    (t) async {
      final repo = FakeRepository();
      await repo.saveCompany(
        name: 'Coffee Co',
        city: 'Manila',
        province: 'Metro Manila',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminLivePanel(
                repository: repo,
                section: 'companies',
                title: 'Companies',
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Create employer account'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, 'Company contact');
      await t.enterText(
        find.byType(TextFormField).last,
        'contact@example.test',
      );
      await t.tap(find.text('Create account'));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 8));
      expect(find.text('Employer account created'), findsOneWidget);
      expect(
        find.text('contact@example.test is linked to Coffee Co.'),
        findsOneWidget,
      );
      expect(find.textContaining('Forgot password'), findsOneWidget);
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
  testWidgets('unnamed suspended account can be reactivated and suspended', (
    t,
  ) async {
    final repo = FakeRepository();
    repo.seekers.add({
      'id': 'test-account',
      'full_name': ' ',
      'account_status': 'suspended',
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AdminLivePanel(
              repository: repo,
              section: 'seekers',
              title: 'PWD job seekers',
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Unnamed job seeker'), findsOneWidget);
    await t.tap(find.text('Manage'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Updated name');
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect(find.text('Updated name'), findsOneWidget);
    for (final action in ['Reactivate', 'Suspend']) {
      await t.tap(find.text(action));
      await t.pumpAndSettle();
      await t.tap(find.text('$action account'));
      await t.pumpAndSettle();
      expect(
        repo.seekers.single['account_status'],
        action == 'Reactivate' ? 'active' : 'suspended',
      );
    }
  });
  testWidgets('live empty results do not show fixture records', (tester) async {
    final repository = FakeRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminLivePanel(
            repository: repository,
            section: 'companies',
            title: 'Companies',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No matching records'), findsOneWidget);
    expect(find.text('Add company'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Next'))
          .onPressed,
      isNull,
    );
  });
  testWidgets(
    'admin can create and edit a company, recover from failure, and cancel',
    (t) async {
      final repo = FakeRepository();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminLivePanel(
                repository: repo,
                section: 'companies',
                title: 'Companies',
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Add company'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save company'));
      await t.pump();
      expect(find.text('Enter a company name.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, ' Test Company ');
      await t.enterText(find.byType(TextFormField).at(1), 'Muntinlupa');
      repo.fail = true;
      await t.tap(find.text('Save company'));
      await t.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      repo.fail = false;
      await t.tap(find.text('Save company'));
      await t.pumpAndSettle();
      expect(find.text('Test Company'), findsOneWidget);
      await t.tap(find.byTooltip('Edit company'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        'Muntinlupa',
      );
      await t.enterText(find.byType(TextFormField).first, 'Updated Company');
      await t.tap(find.text('Save company'));
      await t.pumpAndSettle();
      expect(find.text('Updated Company'), findsOneWidget);
      expect(repo.companies, hasLength(1));
      await t.tap(find.byTooltip('Edit company'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, 'Discard');
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Updated Company'), findsOneWidget);
    },
  );
  testWidgets('failures show retry and do not leak database errors', (
    tester,
  ) async {
    final repository = FakeRepository()..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminLivePanel(
            repository: repository,
            section: 'jobs',
            title: 'Jobs',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Records could not be loaded'), findsOneWidget);
    expect(find.textContaining('private database detail'), findsNothing);
    repository.fail = false;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('No matching records'), findsOneWidget);
  });
}
