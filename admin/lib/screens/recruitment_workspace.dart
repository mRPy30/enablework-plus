import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Record = Map<String, dynamic>;

enum RecruitmentSection { overview, postings, invitations }

class RecruitmentWorkspace extends StatefulWidget {
  const RecruitmentWorkspace(
    this.client, {
    this.administrator = false,
    this.section = RecruitmentSection.overview,
    super.key,
  });
  final SupabaseClient client;
  final bool administrator;
  final RecruitmentSection section;
  @override
  State<RecruitmentWorkspace> createState() => _RecruitmentWorkspaceState();
}

class _RecruitmentWorkspaceState extends State<RecruitmentWorkspace> {
  SupabaseClient get client => widget.client;
  Future<List<List<Record>>>? data;
  bool busy = false;
  String message = '';
  String query = '';
  String status = 'All';
  bool oldestFirst = false;

  Future<List<List<Record>>> load() async => Future.wait([
    client
        .from('employers')
        .select('id,company_name')
        .eq('is_active', true)
        .order('company_name'),
    client
        .from('jobs')
        .select(
          'id,title,description,qualifications,required_skills,employment_type,work_arrangement,city,accessibility_details,status,employer_id,employers(company_name)',
        )
        .order('created_at', ascending: false),
    client
        .from('job_invitations')
        .select()
        .order('created_at', ascending: false),
  ]);

  void refresh() {
    setState(() {
      data = null;
    });
  }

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
          data = null;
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
  ) async {
    final form = GlobalKey<FormState>();
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 12,
                    children: fields(update),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (form.currentState!.validate()) Navigator.pop(ctx, true);
                  },
                  child: Text(confirm),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Widget field(String label, Record values, String key, {int lines = 1}) =>
      TextFormField(
        initialValue: values[key]?.toString() ?? '',
        maxLines: lines,
        validator: (input) {
          final text = input?.trim() ?? '';
          if (const {
                'full_name',
                'email',
                'title',
                'description',
                'qualifications',
              }.contains(key) &&
              text.isEmpty) {
            return 'Enter ${label.toLowerCase()}.';
          }
          if (key == 'email' &&
              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
            return 'Enter a valid email address.';
          }
          if (key == 'name' && text.length < 2) {
            return 'Enter at least two characters.';
          }
          if (key == 'skill_input' &&
              text.split(',').where((s) => s.trim().isNotEmpty).length > 100) {
            return 'Enter up to 100 skills.';
          }
          return null;
        },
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
    validator: (value) =>
        value == null ? 'Select ${label.toLowerCase()}.' : null,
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

  Future<String?> edit(List<Record> companies, [Record? job]) async {
    final values = <String, dynamic>{
      'employment_type': 'full_time',
      'work_arrangement': 'onsite',
      if (companies.length == 1) 'employer_id': companies.first['id'],
      ...?job,
      'skill_input': (job?['required_skills'] as List? ?? const []).join(', '),
    };
    final ok = await dialog(
      job == null ? 'New posting' : 'Edit posting',
      (update) => [
        // The employer query is already RLS-scoped to its own company.  Do not
        // offer a company picker in that portal, which prevents an accidental
        // cross-company selection in the UI even if more company rows become
        // visible later.
        if (job == null && widget.administrator)
          choice(
            'Company',
            values['employer_id'],
            companyOptions(companies),
            (v) => update(() => values['employer_id'] = v),
          ),
        field('Job title', values, 'title'),
        field('Description', values, 'description', lines: 3),
        field('Qualifications', values, 'qualifications', lines: 2),
        field('Required skills (separate with commas)', values, 'skill_input'),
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
    final fields = <String, dynamic>{
      'required_skills': (values['skill_input'] as String)
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList(),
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
      if (values['employer_id'] == null) {
        throw StateError(
          'No active company is linked to this employer account.',
        );
      }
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

  Future<String> sendRandomInvitations() async {
    final sent = await client.rpc('send_random_job_invitations') as int;
    return sent == 0
        ? 'No new invitations. Each active account already has two or has no eligible companies left.'
        : 'Sent $sent new invitations to apply.';
  }

  Future<Record?> searchEmployerCandidate(Record job) async {
    final search = <String, dynamic>{};
    if (!await dialog(
      'Find a job seeker',
      (update) => [field('Name (at least two characters)', search, 'name')],
      'Search',
    )) {
      return null;
    }
    final people = List<Record>.from(
      await client.rpc(
        'invitation_candidates',
        params: {'p_job': job['id'], 'p_name': search['name']},
      ),
    );
    if (people.isEmpty) {
      if (mounted) setState(() => message = 'No matching job seekers found.');
      return null;
    }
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
    if (id == null || !mounted) return null;
    return people.firstWhere((p) => p['id'] == id);
  }

  Future<String?> invite(Record job) async {
    final person = widget.administrator
        ? await showDialog<Record>(
            context: context,
            builder: (_) => _CandidatePicker(
              load: (name) async => List<Record>.from(
                await client.rpc(
                  'admin_invitation_candidates',
                  params: {'p_job': job['id'], 'p_name': name},
                ),
              ),
            ),
          )
        : await searchEmployerCandidate(job);
    if (person == null || !mounted) return null;
    final id = person['id'];
    if (!await dialog(
      'Send job invitation?',
      (_) => [
        Text(
          "Invite ${person['full_name']} to apply for ${job['title']}? They will receive this invitation in EnableWork+.",
        ),
      ],
      'Send invitation',
    )) {
      return null;
    }
    await client.rpc(
      'invite_to_job',
      params: {'p_job': job['id'], 'p_seeker': id},
    );
    return "Invitation sent to ${person['full_name']}.";
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Record>>>(
    future: data ??= load(),
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError) {
        return TextButton(
          onPressed: refresh,
          child: const Text('Could not load recruitment records. Retry'),
        );
      }
      final [companies, jobs, invitations] = snap.requireData;
      final statuses = jobs.map((j) => j['status'].toString()).toSet();
      final selected = statuses.contains(status) ? status : 'All';
      final matches = jobs.where((j) {
        final searchable =
            "${j['title']} ${j['employers']?['company_name']} ${j['id']}"
                .toLowerCase();
        return (selected == 'All' || selected == j['status']) &&
            searchable.contains(query.trim().toLowerCase());
      }).toList();
      final visible = oldestFirst ? matches.reversed.toList() : matches;
      final theme = Theme.of(context);
      final metrics = {
        'Open roles': jobs.where((j) => j['status'] == 'published').length,
        'Total postings': jobs.length,
        'Invitations': invitations.length,
        'Pending invitations': invitations
            .where((i) => i['status'] == 'pending')
            .length,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(switch (widget.section) {
                  RecruitmentSection.overview => 'Recruitment overview',
                  RecruitmentSection.postings => 'Job postings',
                  RecruitmentSection.invitations => 'Company invitations',
                }, style: theme.textTheme.headlineMedium),
              ),
              IconButton(
                tooltip: 'Refresh recruitment records',
                onPressed: busy ? null : refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (message.isNotEmpty)
            Semantics(liveRegion: true, child: Text(message)),
          if (widget.section == RecruitmentSection.overview) ...[
            LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 760
                    ? 4
                    : box.maxWidth >= 340
                    ? 2
                    : 1;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final metric in metrics.entries)
                      SizedBox(
                        width: (box.maxWidth - (cols - 1) * 12) / cols,
                        child: Card.outlined(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Text(
                                  metric.key,
                                  style: theme.textTheme.labelLarge,
                                ),
                                Text(
                                  metric.value.toString(),
                                  style: theme.textTheme.headlineMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const Divider(),
          ],
          if (widget.section != RecruitmentSection.invitations) ...[
            if (widget.section == RecruitmentSection.overview)
              Text('Job posts', style: theme.textTheme.titleLarge),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 270,
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Search jobs or companies',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (value) => setState(() => query = value),
                  ),
                ),
                DropdownButton<String>(
                  value: selected,
                  items: [
                    for (final item in ['All', ...statuses])
                      DropdownMenuItem(
                        value: item,
                        child: Text(item == 'All' ? 'All statuses' : item),
                      ),
                  ],
                  onChanged: (v) => setState(() => status = v ?? 'All'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => oldestFirst = !oldestFirst),
                  icon: const Icon(Icons.sort),
                  label: Text(oldestFirst ? 'Oldest first' : 'Newest first'),
                ),
                FilledButton.icon(
                  onPressed: busy || companies.isEmpty
                      ? null
                      : () => perform(() => edit(companies)),
                  icon: const Icon(Icons.add),
                  label: const Text('New posting'),
                ),
                if (widget.administrator)
                  Tooltip(
                    message: 'Top up each active job seeker to two invitations from different companies they have not applied to.',
                    child: FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => perform(sendRandomInvitations),
                      icon: const Icon(Icons.shuffle),
                      label: const Text('Send random invitations'),
                    ),
                  ),
              ],
            ),
            if (visible.isEmpty)
              Text(
                jobs.isEmpty
                    ? 'No postings yet.'
                    : 'No postings match your search or filter.',
              ),
            LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 940
                    ? 3
                    : box.maxWidth >= 610
                    ? 2
                    : 1;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final job in visible)
                      SizedBox(
                        width: (box.maxWidth - (cols - 1) * 16) / cols,
                        child: Card.outlined(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        job['title'],
                                        style: theme.textTheme.titleMedium,
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      enabled: !busy,
                                      tooltip: 'Posting actions',
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit'),
                                        ),
                                        PopupMenuItem(
                                          value: 'status',
                                          child: Text(
                                            job['status'] == 'published'
                                                ? 'Close posting'
                                                : 'Publish',
                                          ),
                                        ),
                                      ],
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          perform(() => edit(companies, job));
                                        } else {
                                          perform(() async {
                                            await client.rpc(
                                              'set_job_status',
                                              params: {
                                                'p_job_id': job['id'],
                                                'p_status':
                                                    job['status'] == 'published'
                                                    ? 'inactive'
                                                    : 'published',
                                              },
                                            );
                                            return 'Posting updated.';
                                          });
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Chip(label: Text(job['status'])),
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: const Color(0xfff6f7f9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      spacing: 6,
                                      children: [
                                        Text(
                                          job['employers']?['company_name'] ??
                                              '',
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        Text(
                                          [
                                                job['employment_type'],
                                                job['work_arrangement'],
                                                job['city'],
                                              ]
                                              .whereType<String>()
                                              .where((v) => v.isNotEmpty)
                                              .map(
                                                (v) => v.replaceAll('_', ' '),
                                              )
                                              .join(' · '),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (job['status'] == 'published')
                                  OutlinedButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => perform(() => invite(job)),
                                    icon: const Icon(Icons.mail_outline),
                                    label: const Text('Invite to apply'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          if (widget.section != RecruitmentSection.postings) ...[
            if (widget.section == RecruitmentSection.overview) const Divider(),
            if (widget.section == RecruitmentSection.overview)
              Text(
                'Invitations',
                style: Theme.of(context).textTheme.titleLarge,
              ),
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
        ],
      );
    },
  );
}

class _CandidatePicker extends StatefulWidget {
  const _CandidatePicker({required this.load});
  final Future<List<Record>> Function(String) load;
  @override
  State<_CandidatePicker> createState() => _CandidatePickerState();
}

class _CandidatePickerState extends State<_CandidatePicker> {
  String query = '';
  late Future<List<Record>> results = widget.load('');
  void search(String value) => setState(() {
    query = value;
    results = widget.load(value);
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Find a job seeker'),
    content: SizedBox(
      width: 420,
      height: 340,
      child: Column(
        children: [
          TextField(
            decoration: const InputDecoration(
              labelText: 'Search by name',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: search,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Record>>(
              future: results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () => search(query),
                      child: const Text('Could not load job seekers. Retry'),
                    ),
                  );
                }
                final people = snapshot.requireData;
                if (people.isEmpty)
                  return const Center(
                    child: Text('No eligible job seekers found.'),
                  );
                return ListView.builder(
                  itemCount: people.length,
                  itemBuilder: (_, index) {
                    final person = people[index];
                    final id = person['id'] as String;
                    return ListTile(
                      title: Text(person['full_name']),
                      subtitle: Text(
                        'Account ending in ${id.substring(id.length - 8)}',
                      ),
                      onTap: () => Navigator.pop(context, person),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}
