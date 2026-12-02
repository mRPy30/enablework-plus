import 'package:flutter/material.dart';

import '../widgets/workspace_widgets.dart';
import '../models/career_preview.dart';
import '../services/seeker_repository.dart';

class JobInvitations extends StatefulWidget {
  const JobInvitations({
    required this.repository,
    required this.onOpen,
    super.key,
  });
  final SupabaseSeekerRepository repository;
  final ValueChanged<JobListing> onOpen;
  @override
  State<JobInvitations> createState() => _JobInvitationsState();
}

class _JobInvitationsState extends State<JobInvitations> {
  Future<List<Map<String, dynamic>>>? items;
  bool busy = false;
  String message = '';
  Future<List<Map<String, dynamic>>> load() async => widget
      .repository
      .auth
      .client
      .from('job_invitations')
      .select('id,job_id,job_title,company_name,status')
      .eq('seeker_id', widget.repository.userId)
      .order('created_at', ascending: false);

  Future<void> respond(
    Map<String, dynamic> item, {
    required bool decline,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      if (decline) {
        await widget.repository.auth.client.rpc(
          'close_job_invitation',
          params: {'p_id': item['id'], 'p_status': 'declined'},
        );
        if (mounted) {
          setState(() {
            items = null;
          });
        }
      } else {
        final job = await widget.repository.loadJob(item['job_id']);
        if (mounted) widget.onOpen(job);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message = 'This invitation or posting may have changed. Refresh and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const CareerHeading(
        'Invitations to apply',
        icon: Icons.mail_outline_rounded,
      ),
      TextButton(
        onPressed: busy
            ? null
            : () => setState(() {
                items = null;
              }),
        child: const Text('Refresh invitations'),
      ),
      if (message.isNotEmpty) Semantics(liveRegion: true, child: Text(message)),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: items ??= load(),
        builder: (ctx, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Loading invitations',
            );
          }
          if (snapshot.hasError) {
            return const Text('Could not load invitations.');
          }
          if (snapshot.requireData.isEmpty) {
            return const Text('No invitations yet.');
          }
          return Column(
            spacing: 12,
            children: [
              for (final item in snapshot.requireData)
                Card(
                  child: ListTile(
                    title: Text(item['job_title']),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("${item['company_name']} · ${item['status']}"),
                        if (item['status'] == 'pending')
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => respond(item, decline: false),
                                child: const Text('Review job'),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => respond(item, decline: true),
                                child: const Text('Decline invitation'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
