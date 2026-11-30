import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/app_config.dart';
import 'services/auth_callback.dart';
import 'services/auth_service.dart';
import 'services/admin_repository.dart';
import 'models/console_portal.dart';
import 'screens/auth_screen.dart';
import 'screens/admin_shell.dart';
import 'screens/employer_shell.dart';
import 'theme/admin_theme.dart';
import 'widgets/admin_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final passwordSetup = requestsPasswordSetup(Uri.base);
  final callbackError = initialAuthError(Uri.base);
  final portal = ConsolePortal.fromUri(Uri.base);
  try {
    final config = AppConfig.fromEnvironment();
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      debug: false,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        localStorage: SharedPreferencesLocalStorage(
          persistSessionKey:
              'enablework-${Uri.parse(config.url).host}-${portal.name}-session',
        ),
        // Surface rejected callbacks immediately, without an asynchronous
        // Auth stream error racing the first screen's subscription.
        detectSessionInUri: callbackError == null,
      ),
    );
    runApp(
      MainApp(
        service: AuthService(
          Supabase.instance.client,
          sameBrowserRedirect(Uri.base, config.redirectUrl),
          expectedRole: portal.role,
        ),
        portal: portal,
        passwordSetup: passwordSetup,
        initialMessage: callbackError,
      ),
    );
  } catch (_) {
    runApp(const MainApp());
  }
}

class MainApp extends StatelessWidget {
  const MainApp({
    this.service,
    this.passwordSetup = false,
    this.initialMessage,
    this.portal = ConsolePortal.administrator,
    super.key,
  });
  final AuthService? service;
  final bool passwordSetup;
  final String? initialMessage;
  final ConsolePortal portal;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: portal.title,
    debugShowCheckedModeBanner: false,
    theme: AdminTheme.light(),
    home: Scaffold(
      appBar: AppBar(title: Text(portal.title)),
      body: SafeArea(
        child: service == null
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AdminBrand(),
                            const SizedBox(height: 14),
                            Text(
                              'Connection configuration required',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Configure the approved EnableWork+ Supabase connection to enable ${portal.signInLabel.toLowerCase()} authentication. No preview records are shown.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : AuthScreen(
                service: service!,
                portal: portal,
                passwordSetup: passwordSetup,
                initialMessage: initialMessage,
                authenticatedBuilder: (context, signOut) =>
                    portal == ConsolePortal.administrator
                    ? AdminShell(
                        onSignOut: signOut,
                        repository: AdminRepository(service!),
                      )
                    : EmployerShell(
                        client: service!.client,
                        onSignOut: signOut,
                      ),
              ),
      ),
    ),
  );
}
