import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'recruitment_workspace.dart';

/// Employer-only shell.  It intentionally exposes only the recruitment
/// workspace associated with the signed-in employer's RLS-scoped company.
class EmployerShell extends StatelessWidget {
  const EmployerShell({
    required this.client,
    required this.onSignOut,
    super.key,
  });

  final SupabaseClient client;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('EnableWork+ Employer'),
      actions: [
        TextButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Manage your company postings and invitations.',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 20),
          RecruitmentWorkspace(client),
        ],
      ),
    ),
  );
}
