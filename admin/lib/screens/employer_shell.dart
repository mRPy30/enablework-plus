import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_ui.dart';
import 'console_frame.dart';
import 'recruitment_workspace.dart';

class EmployerShell extends StatefulWidget {
  const EmployerShell({
    required this.client,
    required this.onSignOut,
    super.key,
  });

  final SupabaseClient client;
  final Future<void> Function() onSignOut;

  @override
  State<EmployerShell> createState() => _EmployerShellState();
}

class _EmployerShellState extends State<EmployerShell> {
  RecruitmentSection section = RecruitmentSection.overview;
  static const destinations = {
    RecruitmentSection.overview: ('Overview', Icons.dashboard_outlined),
    RecruitmentSection.postings: ('Job postings', Icons.work_outline),
    RecruitmentSection.invitations: ('Invitations', Icons.mail_outline),
  };

  Widget navigation(bool compact) => Material(
    color: Colors.white,
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Image.asset(
              'assets/branding/enablework-plus-logo.png',
              height: compact ? 42 : 92,
              semanticLabel: 'EnableWork+ employer console',
            ),
          ),
          const Divider(height: 1, color: AdminUi.border),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Text(
                    'EMPLOYER',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                for (final entry in destinations.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      selected: section == entry.key,
                      selectedColor: Colors.white,
                      selectedTileColor: AdminUi.primary,
                      leading: Icon(entry.value.$2),
                      title: Text(entry.value.$1),
                      onTap: () {
                        setState(() => section = entry.key);
                        if (compact) Navigator.of(context).pop();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AdminUi.border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: widget.onSignOut,
                style: AdminUi.outlinedButton,
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final title = destinations[section]!.$1;
    return ConsoleFrame(
      title: title,
      navigation: navigation,
      onSignOut: widget.onSignOut,
      topBar: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: AdminUi.border)),
        ),
        child: Row(
          children: [
            const Text('Employer'),
            const Icon(Icons.chevron_right, color: AdminUi.muted),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const Icon(Icons.business_outlined, color: AdminUi.primary),
          ],
        ),
      ),
      content: RecruitmentWorkspace(widget.client, section: section),
    );
  }
}
