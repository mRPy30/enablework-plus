import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Record = Map<String, dynamic>;

class RecruitmentWorkspace extends StatefulWidget {
  const RecruitmentWorkspace(
    this.client, {
    this.administrator = false,
    super.key,
  });
  final SupabaseClient client;
  final bool administrator;
  @override
  State<RecruitmentWorkspace> createState() => _RecruitmentWorkspaceState();
}

class _RecruitmentWorkspaceState extends State<RecruitmentWorkspace> {
  SupabaseClient get client => widget.client;
  late var data = load();
  bool busy = false;
  String message = '';

  Future<List<List<Record>>> load() => Future.wait([
    client
        .from('employers')
        .select('id,company_name')
        .eq('is_active', true)
        .order('company_name'),
    client
        .from('jobs')
        .select(
          'id,title,description,qualifications,employment_type,work_arrangement,city,accessibility_details,status,employer_id,employers(company_name)',
        )
        .order('created_at', ascending: false),
    client
        .from('job_invitations')
        .select()
        .order('created_at', ascending: false),
  ]);

  Future<void> perform(Future<String?> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final result = await action();
      if (mounted && result != null) {
        setState(() {
          message = result;
          data = load();
        });
      }
    } on FunctionException catch (e) {
      if (mounted) {
        setState(
          () => message = e.details is Map
              ? e.details['message']?.toString() ?? 'Account request failed.'
              : 'Account request failed.',
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => message = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => message = 'Could not complete the request. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> dialog(
    String title,
    List<Widget> Function(StateSetter) fields,
    String confirm,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: fields(update),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(confirm),
              ),
            ],
          ),
        ),
      ) ??
      false;

  Widget field(String label, Record values, String key, {int lines = 1}) =>
      TextFormField(
        initialValue: values[key]?.toString() ?? '',
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => values[key] = v.trim(),
      );

  Widget choice(
    String label,
    String? selected,
    Map<String, String> options,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    initialValue: selected,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: options.entries
        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
        .toList(),
    onChanged: (v) {
      if (v != null) change(v);
    },
  );

  Map<String, String> companyOptions(List<Record> companies) => {
    for (final c in companies) c['id'] as String: c['company_name'] as String,
  };

  Future<String?> provision(List<Record> companies) async {
    final values = <String, dynamic>{'role': 'job_seeker'};
    final ok = await dialog(
      'Create account',
      (update) => [
        field('Full name', values, 'full_name'),
        field('Email', values, 'email'),
        choice('Account type', values['role'], {
          'job_seeker': 'PWD job seeker',
          'employer': 'Employer',
        }, (v) => update(() => values['role'] = v)),
        if (values['role'] == 'employer')
          choice(
            'Company',
            values['company_id'],
            companyOptions(companies),
            (v) => update(() => values['company_id'] = v),
          ),
      ],
      'Create account',
    );
    if (!ok) return null;
    final response = await client.functions.invoke(
      'provision-account',
      body: values,
    );
    return response.data['message'] as String;
  }

  Future<String?> edit(List<Record> companies, [Record? job]) async {
    final values = <String, dynamic>{
      'employment_type': 'full_time',
      'work_arrangement': 'onsite',
      if (companies.length == 1) 'employer_id': companies.first['id'],
      ...?job,
    };
    final ok = await dialog(
      job == null ? 'New posting' : 'Edit posting',
      (update) => [
        if (job == null)
          choice(
            'Company',
            values['employer_id'],
            companyOptions(companies),
            (v) => update(() => values['employer_id'] = v),
          ),
        field('Job title', values, 'title'),
        field('Description', values, 'description', lines: 3),
        field('Qualifications', values, 'qualifications', lines: 2),
        field('City', values, 'city'),
        field(
          'Accessibility and accommodations',
          values,
          'accessibility_details',
          lines: 2,
        ),
        choice('Employment type', values['employment_type'], {
          'full_time': 'Full time',
          'part_time': 'Part time',
          'contract': 'Contract',
          'internship': 'Internship',
        }, (v) => update(() => values['employment_type'] = v)),
        choice('Work arrangement', values['work_arrangement'], {
          'onsite': 'Onsite',
          'remote': 'Remote',
          'hybrid': 'Hybrid',
        }, (v) => update(() => values['work_arrangement'] = v)),
      ],
      'Save',
    );
    if (!ok) return null;
    for (final key in [
      'employer_id',
      'title',
      'description',
      'qualifications',
    ]) {
      if ((values[key]?.toString() ?? '').isEmpty) {
        return 'Company, title, description and qualifications are required.';
      }
    }
    final fields = {
      for (final k in [
        'title',
        'description',
        'qualifications',
        'employment_type',
        'work_arrangement',
        'city',
        'accessibility_details',
      ])
        k: values[k],
    };
    if (job == null) {
      await client.from('jobs').insert({
        ...fields,
        'employer_id': values['employer_id'],
      });
    } else {
      await client
          .from('jobs')
          .update(fields)
          .eq('id', job['id'])
          .select('id')
          .single();
    }
    return 'Posting saved.';
  }

  Future<String?> invite(Record job) async {
    final search = <String, dynamic>{};
    if (!await dialog(
      'Find a job seeker',
      (update) => [field('Name (at least two characters)', search, 'name')],
      'Search',
    )) {
      return null;
    }
    if ((search['name']?.toString().length ?? 0) < 2) {
      return 'Enter at least two characters.';
    }
    final people = List<Record>.from(
      await client.rpc(
        'invitation_candidates',
        params: {'p_job': job['id'], 'p_name': search['name']},
      ),
    );
    if (people.isEmpty) return 'No matching job seekers found.';
    if (!mounted) return null;
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text("Invite to ${job['title']}"),
        children: [
          for (final person in people)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, person['id']),
              child: Text(person['full_name']),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (id == null) return null;
    await client.rpc(
      'invite_to_job',
      params: {'p_job': job['id'], 'p_seeker': id},
    );
    return 'Invitation sent.';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Record>>>(
    future: data,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError) {
        return TextButton(
          onPressed: () => setState(() => data = load()),
          child: const Text('Could not load recruitment records. Retry'),
        );
      }
      final [companies, jobs, invitations] = snap.requireData;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recruitment',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (message.isNotEmpty)
            Semantics(liveRegion: true, child: Text(message)),
          Wrap(
            spacing: 8,
            children: [
              if (widget.administrator)
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => perform(() => provision(companies)),
                  child: const Text('Create account'),
                ),
              FilledButton(
                onPressed: busy || companies.isEmpty
                    ? null
                    : () => perform(() => edit(companies)),
                child: const Text('New posting'),
              ),
              TextButton(
                onPressed: busy ? null : () => setState(() => data = load()),
                child: const Text('Refresh'),
              ),
            ],
          ),
          for (final job in jobs)
            Card(
              child: ListTile(
                title: Text(job['title']),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${job['employers']?['company_name'] ?? ''} · ${job['status']}",
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => perform(() => edit(companies, job)),
                          child: const Text('Edit'),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => perform(() async {
                                  await client.rpc(
                                    'set_job_status',
                                    params: {
                                      'p_job_id': job['id'],
                                      'p_status': job['status'] == 'published'
                                          ? 'inactive'
                                          : 'published',
                                    },
                                  );
                                  return 'Posting updated.';
                                }),
                          child: Text(
                            job['status'] == 'published'
                                ? 'Close posting'
                                : 'Publish',
                          ),
                        ),
                        if (job['status'] == 'published')
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => perform(() => invite(job)),
                            child: const Text('Invite to apply'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Text('Invitations', style: Theme.of(context).textTheme.titleLarge),
          if (invitations.isEmpty) const Text('No invitations yet.'),
          for (final i in invitations)
            ListTile(
              title: Text("${i['recipient_name']} · ${i['job_title']}"),
              subtitle: Text("${i['company_name']} · ${i['status']}"),
              trailing: i['status'] == 'pending'
                  ? TextButton(
                      onPressed: busy
                          ? null
                          : () => perform(() async {
                              await client.rpc(
                                'close_job_invitation',
                                params: {
                                  'p_id': i['id'],
                                  'p_status': 'withdrawn',
                                },
                              );
                              return 'Invitation withdrawn.';
                            }),
                      child: const Text('Withdraw'),
                    )
                  : null,
            ),
        ],
      );
    },
  );
}
