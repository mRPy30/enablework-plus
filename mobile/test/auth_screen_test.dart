import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:enablework_plus/screens/auth_screen.dart';
import 'package:enablework_plus/services/auth_service.dart';
import 'package:enablework_plus/models/account_profile.dart';

// No actual client, network requests, background isolates or credentials.
class SignedOutAuthService implements AuthService {
  @override
  SupabaseClient get client => throw UnimplementedError();
  @override
  String get redirectUrl => 'http://127.0.0.1:3000/';
  @override
  bool get hasSession => false;
  @override
  String? get userId => null;
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
  @override
  Future<AccountProfile> requireAccess() async =>
      throw StateError('Signed out');
  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<void> signOut() async {}
  @override
  Future<void> requestPasswordReset(String email) async {}
  @override
  Future<void> updatePassword(String password) async {}
  @override
  Future<void> signUp(String email, String password, String fullName) async {}
}

void main() {
  testWidgets(
    'account guide speaks registration steps and keeps credentials private',
    (t) async {
      const channel = MethodChannel('enablework_plus/tts');
      final spoken = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'speak')
          spoken.add(call.arguments['text'] as String);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      bool enabled = false;
      final service = SignedOutAuthService();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, update) => AuthScreen(
                service: service,
                accountVoice: enabled,
                onAccountVoice: (value) => update(() => enabled = value),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(spoken, isEmpty);
      await t.tap(find.text('Turn on voice guide'));
      await t.pumpAndSettle();
      expect(spoken.last, contains('Sign in'));
      final register = find.text('Register as a job seeker');
      await t.ensureVisible(register);
      Future<void> activate(Finder control) async {
        final point = t.getCenter(control);
        await t.tapAt(point);
        await t.pump(const Duration(milliseconds: 400));
        await t.tapAt(point);
        await t.pump(const Duration(milliseconds: 70));
        await t.tapAt(point);
        await t.pumpAndSettle();
      }

      await activate(register);
      await t.pumpAndSettle();
      expect(spoken.last, contains('confirmation link'));
      await t.enterText(find.byType(TextField).last, 'privateExamplePassword');
      await t.pumpAndSettle();
      expect(spoken.last, contains('twelve characters'));
      expect(spoken.join(' '), isNot(contains('privateExamplePassword')));
      await activate(find.text('Turn off voice guide'));
      await t.pumpAndSettle();
      expect(find.text('Turn on voice guide'), findsOneWidget);
    },
  );
  testWidgets('role-specific authentication actions match the approved role', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AuthScreen(service: SignedOutAuthService())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Register as a job seeker'), findsOneWidget);
    expect(find.text('PWD Job Seeker'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
