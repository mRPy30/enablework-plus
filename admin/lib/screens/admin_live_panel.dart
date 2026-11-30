import 'package:flutter/material.dart';

import '../services/admin_repository.dart';
import '../widgets/admin_widgets.dart';
import 'company_editor.dart';

class AdminLivePanel extends StatefulWidget {
  const AdminLivePanel({
    required this.repository,
    required this.section,
    required this.title,
    super.key,
  });
  final AdminDataSource repository;
  final String section, title;
  @override
  State<AdminLivePanel> createState() => _AdminLivePanelState();
}

class _AdminLivePanelState extends State<AdminLivePanel> {
  int _page = 0;
  final _saving = <String>{};
  String _search = '';
  late Future<Object> _result = _load();
  Future<Object> _load() => widget.section == 'overview'
      ? widget.repository.counts()
      : widget.repository.records(widget.section, _page);
  void _refresh() => setState(() {
    _result = _load();
  });

  Future<void> _editCompany([Map<String, dynamic>? company]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          CompanyEditor(repository: widget.repository, company: company),
    );
    if (!mounted || saved != true) return;
    _refresh();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(company == null ? 'Company added.' : 'Company updated.'),
      ),
    );
  }

  Future<void> _accountDialog({
    Map<String, dynamic>? seeker,
    Map<String, dynamic>? company,
  }) async {
    final form = GlobalKey<FormState>();
    var name = seeker?['full_name'] as String? ?? '';
    var contact = seeker?['phone'] as String? ?? '';
    final edit = seeker != null;
    final title = edit
        ? 'Manage job seeker'
        : company == null
        ? 'Create job seeker account'
        : 'Create employer account';
    bool saving = false;
    String? error;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (edit) ...[
                      SelectableText(_details(seeker)),
                      if (seeker['created_at'] != null)
                        Text("Created ${seeker['created_at']}"),
                    ],
                    if (company != null)
                      Text("Company: ${company['company_name']}"),
                    TextFormField(
                      initialValue: name,
                      enabled: !saving,
                      maxLength: 120,
                      decoration: const InputDecoration(labelText: 'Full name'),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Enter a full name.'
                          : null,
                      onChanged: (v) => name = v,
                    ),
                    TextFormField(
                      initialValue: contact,
                      enabled: !saving,
                      maxLength: edit ? 32 : null,
                      keyboardType: edit
                          ? TextInputType.phone
                          : TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: edit ? 'Phone (optional)' : 'Email',
                      ),
                      validator: (v) =>
                          !edit &&
                              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch((v ?? '').trim())
                          ? 'Enter a valid email.'
                          : null,
                      onChanged: (v) => contact = v,
                    ),
                    if (error != null)
                      Semantics(liveRegion: true, child: Text(error!)),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        update(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          var message = 'Job seeker details saved.';
                          if (edit) {
                            await widget.repository.editSeeker(
                              seeker['id'],
                              name.trim(),
                              contact.trim(),
                            );
                          } else {
                            message = await widget.repository.createAccount(
                              name.trim(),
                              contact.trim(),
                              companyId: company?['id'],
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx, message);
                        } catch (_) {
                          if (ctx.mounted)
                            update(() {
                              saving = false;
                              error = edit
                                  ? 'Could not save changes. Check your connection and try again.'
                                  : 'Could not confirm account creation. Check the email and existing accounts before retrying.';
                            });
                        }
                      },
                child: Text(
                  saving
                      ? 'Saving…'
                      : edit
                      ? 'Save changes'
                      : 'Create account',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    _refresh();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
  }

  String _title(Map<String, dynamic> row) => switch (widget.section) {
    'seekers' =>
      (row['full_name'] as String?)?.trim().isNotEmpty == true
          ? row['full_name'].trim()
          : 'Unnamed job seeker',
    'companies' => '${row['company_name']}',
    'jobs' => '${row['title']}',
    _ => '${(row['jobs'] as Map?)?['title'] ?? 'Application'}',
  };
  String _details(Map<String, dynamic> row) => switch (widget.section) {
    'seekers' => '${row['account_status']} · Account ${row['id']}',
    'companies' =>
      '${row['city'] ?? ''} ${row['province'] ?? ''} · '
          '${row['is_active'] == true ? 'Active' : 'Inactive'}',
    'jobs' =>
      '${(row['employers'] as Map?)?['company_name'] ?? ''} · '
          '${row['status']} · ${row['work_arrangement']}',
    _ =>
      '${((row['job_seeker_profiles'] as Map?)?['profiles'] as Map?)?['full_name'] ?? 'Applicant'} · '
          '${row['status']} · ${row['submitted_at']}',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AdminPageHeader(
        title: widget.title,
        subtitle: 'Live records from the shared EnableWork+ backend.',
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh'),
        ),
      ),
      const SizedBox(height: 16),
      FutureBuilder<Object>(
        future: _result,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading administrator records',
              ),
            );
          }
          if (snapshot.hasError) {
            return const AdminUnavailableCard(
              title: 'Records could not be loaded',
              message: 'Check your connection and administrator access, then select Refresh.',
            );
          }
          if (widget.section == 'overview') {
            final counts = snapshot.data! as Map<String, int>;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in counts.entries)
                  Card(
                    child: ListTile(
                      title: Text(item.key),
                      trailing: Text(
                        '${item.value}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ),
                const AdminUnavailableCard(
                  title: 'AI matching deferred',
                  message:
                      'AI scanning and recommendations are not yet available.',
                ),
              ],
            );
          }
          final rows = snapshot.data! as List<Map<String, dynamic>>;
          final filtered = rows
              .where(
                (r) => '${_title(r)} ${_details(r)}'.toLowerCase().contains(
                  _search.toLowerCase(),
                ),
              )
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.section == 'seekers')
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => _accountDialog(),
                    icon: const Icon(Icons.person_add_outlined),
                    label: const Text('Create job seeker account'),
                  ),
                ),
              if (widget.section == 'companies')
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: () => _editCompany(),
                    icon: const Icon(Icons.add_business),
                    label: const Text('Add company'),
                  ),
                ),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Search this page',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => _search = value),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const AdminEmptyTable(
                  title: 'No matching records',
                  message: 'No records are available on this page. No sample data is shown.',
                ),
              for (final row in filtered) _recordCard(row),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: _page == 0
                        ? null
                        : () {
                            _page--;
                            _refresh();
                          },
                    child: const Text('Previous'),
                  ),
                  Text('Page ${_page + 1}'),
                  OutlinedButton(
                    onPressed: rows.length < 25
                        ? null
                        : () {
                            _page++;
                            _refresh();
                          },
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ],
  );

  Widget _recordCard(Map<String, dynamic> row) {
    if (widget.section == 'seekers') {
      final id = row['id'] as String;
      final active = row['account_status'] == 'active';
      final action = active ? 'Suspend' : 'Reactivate';
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_title(row), style: Theme.of(context).textTheme.titleMedium),
              SelectableText(_details(row)),
              TextButton.icon(
                onPressed: () => _accountDialog(seeker: row),
                icon: const Icon(Icons.manage_accounts_outlined),
                label: const Text('Manage'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _saving.contains(id)
                    ? null
                    : () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('$action job seeker?'),
                            content: Text(
                              "${_title(row)}\nAccount $id\n\n${active ? 'This account will lose access to job seeker features.' : 'This account will regain access to job seeker features.'}",
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text('$action account'),
                              ),
                            ],
                          ),
                        );
                        if (confirm != true || !mounted || _saving.contains(id))
                          return;
                        setState(() => _saving.add(id));
                        try {
                          await widget.repository.setSeekerStatus(
                            id,
                            active ? 'suspended' : 'active',
                          );
                          if (mounted) _refresh();
                        } catch (_) {
                          if (mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not confirm the change. Refresh to check the account status.',
                                ),
                              ),
                            );
                        } finally {
                          if (mounted) setState(() => _saving.remove(id));
                        }
                      },
                child: Text(action),
              ),
            ],
          ),
        ),
      );
    }
    final applicationId = row['id'] as String?;
    final status = row['status'] as String?;
    final canUpdate =
        widget.section == 'applications' &&
        applicationId != null &&
        status != null &&
        widget.repository is AdminRepository;
    return Card(
      child: ListTile(
        title: Text(_title(row)),
        subtitle: widget.section == 'companies'
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_details(row)),
                  TextButton.icon(
                    onPressed: row['is_active'] == true
                        ? () => _accountDialog(company: row)
                        : null,
                    icon: const Icon(Icons.person_add_outlined),
                    label: const Text('Create employer account'),
                  ),
                ],
              )
            : Text(_details(row)),
        trailing: widget.section == 'companies'
            ? IconButton(
                tooltip: 'Edit company',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editCompany(row),
              )
            : canUpdate
            ? _ApplicationStatusAction(
                status: status,
                onChanged: (next) async {
                  await (widget.repository as AdminRepository)
                      .updateApplicationStatus(applicationId, next);
                  if (mounted) _refresh();
                },
              )
            : null,
      ),
    );
  }
}

class _ApplicationStatusAction extends StatefulWidget {
  const _ApplicationStatusAction({
    required this.status,
    required this.onChanged,
  });
  final String status;
  final Future<void> Function(String status) onChanged;
  @override
  State<_ApplicationStatusAction> createState() =>
      _ApplicationStatusActionState();
}

class _ApplicationStatusActionState extends State<_ApplicationStatusAction> {
  bool _busy = false;
  late String _status = widget.status;

  List<String> get _options => switch (_status) {
    'submitted' => const ['under_review', 'rejected'],
    'under_review' => const ['shortlisted', 'rejected'],
    'shortlisted' => const ['hired', 'rejected'],
    _ => const [],
  };

  @override
  Widget build(BuildContext context) {
    final options = [_status, ..._options];
    return DropdownButton<String>(
      value: _status,
      items: [
        for (final value in options)
          DropdownMenuItem(value: value, child: Text(value)),
      ],
      onChanged: _busy
          ? null
          : (next) async {
              if (next == null || next == _status) return;
              setState(() => _busy = true);
              try {
                await widget.onChanged(next);
                if (mounted) setState(() => _status = next);
              } catch (_) {
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('Status could not be updated.')),
                );
              } finally {
                if (mounted) setState(() => _busy = false);
              }
            },
    );
  }
}
