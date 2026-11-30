import 'account_profile.dart';

/// The two protected web entry points.  The route is deliberately part of the
/// portal identity: an employer must not receive the administrator shell (or
/// vice versa) merely because both use the same Supabase project.
enum ConsolePortal {
  administrator(
    path: '/admin',
    title: 'EnableWork+ Admin',
    signInLabel: 'System Administrator',
    role: AppRole.systemAdministrator,
  ),
  employer(
    path: '/employer',
    title: 'EnableWork+ Employer',
    signInLabel: 'Employer',
    role: AppRole.employer,
  );

  const ConsolePortal({
    required this.path,
    required this.title,
    required this.signInLabel,
    required this.role,
  });

  final String path;
  final String title;
  final String signInLabel;
  final AppRole role;

  static ConsolePortal fromUri(Uri uri) =>
      uri.path.startsWith('/employer') ? employer : administrator;
}
