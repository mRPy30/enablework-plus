import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../services/admin_repository.dart';
import 'admin_ui.dart';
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

  String _creationError(Object failure) {
    if (failure is! FunctionException || failure.status == 0) {
      return 'No confirmation received. Check your connection and existing accounts before retrying.';
    }
    final issue = switch (failure.status) {
      401 => 'The service rejected your admin session. Sign in again.',
      403 => 'An active system administrator account is required.',
      404 => 'The account provisioning function could not be found.',
      409 => 'The account request was rejected. Check whether this email is already registered before retrying.',
      400 => 'Check the email, full name, and active company. If all are correct, check the provisioning function logs.',
      429 => 'Too many requests. Please wait before trying again.',
      _ => 'Check the provisioning function logs and existing accounts before retrying.',
    };
    return 'Account creation (HTTP ${failure.status}). $issue';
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
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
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
                        } catch (failure) {
                          if (ctx.mounted)
                            update(() {
                              saving = false;
                              error = edit
                                  ? 'Could not save changes. Check your connection and try again.'
                                  : _creationError(failure);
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
    if (company != null && !edit) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          icon: Icon(Icons.check_circle_outline, color: Theme.of(dialogContext).colorScheme.primary),
          title: const Text('Employer account created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText("${contact.trim()} is linked to ${company['company_name']}."),
              const SizedBox(height: 16),
              const Text('Ask the employer to open the Employer portal, enter this email, and choose Forgot password. Open the reset link from the inbox in the same browser, then set a password and sign in.'),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      return;
    }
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


  // ───────────────────────── UI ─────────────────────────

  static const _gradients = <List<Color>>[
    [Color(0xFF22A06B), Color(0xFF0E6B49)],
    [Color(0xFF64748B), Color(0xFF3B4764)],
    [Color(0xFFF2B01E), Color(0xFFC98200)],
    [Color(0xFFF43F5E), Color(0xFFC4103F)],
  ];

  IconData _countIcon(String key) {
    final k = key.toLowerCase();
    if (k.contains('seeker') || k.contains('pwd')) return Icons.people_outline;
    if (k.contains('compan') || k.contains('employer')) {
      return Icons.business_outlined;
    }
    if (k.contains('job') || k.contains('post')) return Icons.work_outline;
    if (k.contains('applic')) return Icons.assignment_outlined;
    return Icons.insights_outlined;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeading(
        title: widget.title,
        subtitle: 'Live records from the shared EnableWork+ backend.',
        actions: [
          OutlinedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Refresh'),
            style: AdminUi.outlinedButton,
          ),
          if (widget.section == 'seekers')
            FilledButton.icon(
              onPressed: () => _accountDialog(),
              icon: const Icon(Icons.person_add_outlined, size: 18),
              label: const Text('Create job seeker account'),
              style: AdminUi.filledButton,
            ),
          if (widget.section == 'companies')
            FilledButton.icon(
              onPressed: () => _editCompany(),
              icon: const Icon(Icons.add_business, size: 18),
              label: const Text('Add company'),
              style: AdminUi.filledButton,
            ),
        ],
      ),
      const SizedBox(height: 24),
      FutureBuilder<Object>(
        future: _result,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading administrator records',
                ),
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
            return _overview(snapshot.data! as Map<String, int>);
          }
          final rows = snapshot.data! as List<Map<String, dynamic>>;
          final filtered = rows
              .where(
                (r) => '${_title(r)} ${_details(r)}'.toLowerCase().contains(
                  _search.toLowerCase(),
                ),
              )
              .toList();
          return _records(rows, filtered);
        },
      ),
    ],
  );

  // ── Overview ──
  Widget _overview(Map<String, int> counts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 920
              ? 4
              : box.maxWidth >= 520
              ? 2
              : 1;
          final width = columns == 1
              ? box.maxWidth
              : (box.maxWidth - (columns - 1) * 16) / columns;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final (i, item) in counts.entries.indexed)
                SizedBox(
                  width: width,
                  child: GradientStatCard(
                    label: item.key,
                    value: '${item.value}',
                    icon: _countIcon(item.key),
                    colors: _gradients[i % _gradients.length],
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 20),
      const AdminUnavailableCard(
        title: 'AI matching deferred',
        message: 'AI scanning and recommendations are not yet available.',
      ),
    ],
  );

  // ── Records (table on desktop, cards on mobile) ──
  Widget _records(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> filtered,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AdminCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                decoration: AdminUi.searchDecoration('Search this page'),
                onChanged: (value) => setState(() => _search = value),
              ),
            ),
            const SizedBox(width: 14),
            Text(
              '${filtered.length} ${filtered.length == 1 ? 'record' : 'records'}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AdminUi.muted,
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (filtered.isEmpty)
        const AdminEmptyTable(
          title: 'No matching records',
          message: 'No records are available on this page. No sample data is shown.',
        )
      else
        LayoutBuilder(
          builder: (context, box) =>
              box.maxWidth >= 820 ? _wideTable(filtered) : _cardList(filtered),
        ),
      const SizedBox(height: 16),
      _pager(rows.length),
    ],
  );

  List<(String, int)> get _columns => switch (widget.section) {
    'seekers' => const [
      ('Job seeker', 4),
      ('Status', 2),
      ('Phone', 2),
      ('Created', 2),
      ('Actions', 4),
    ],
    'companies' => const [
      ('Company', 4),
      ('Location', 3),
      ('Status', 2),
      ('Actions', 4),
    ],
    'jobs' => const [
      ('Job title', 4),
      ('Company', 3),
      ('Status', 2),
      ('Arrangement', 2),
    ],
    _ => const [
      ('Job', 4),
      ('Applicant', 3),
      ('Submitted', 2),
      ('Status', 3),
    ],
  };

  Widget _wideTable(List<Map<String, dynamic>> rows) {
    final cols = _columns;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AdminUi.cardDecoration,
      child: Column(
        children: [
          Container(
            color: AdminUi.tableHead,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                for (final c in cols)
                  Expanded(
                    flex: c.$2,
                    child: Text(
                      c.$1.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .7,
                        color: AdminUi.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final row in rows) ...[
            const Divider(height: 1, color: AdminUi.border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  for (final (i, cell) in _cells(row).indexed)
                    Expanded(
                      flex: cols[i].$2,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: cell,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cardList(List<Map<String, dynamic>> rows) => Column(
    children: [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AdminCard(
            padding: const EdgeInsets.all(16),
            child: _narrowRow(row),
          ),
        ),
    ],
  );

  Widget _narrowRow(Map<String, dynamic> row) {
    final cols = _columns;
    final cells = _cells(row);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cells.first,
        const SizedBox(height: 12),
        for (var i = 1; i < cells.length; i++)
          if (cols[i].$1 == 'Actions') ...[
            const Divider(height: 20, color: AdminUi.border),
            cells[i],
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      cols[i].$1,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AdminUi.muted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: cells[i],
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _pager(int count) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      OutlinedButton(
        onPressed: _page == 0
            ? null
            : () {
                _page--;
                _refresh();
              },
        style: AdminUi.outlinedButton,
        child: const Text('Previous'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          'Page ${_page + 1}',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AdminUi.ink,
          ),
        ),
      ),
      OutlinedButton(
        onPressed: count < 25
            ? null
            : () {
                _page++;
                _refresh();
              },
        style: AdminUi.outlinedButton,
        child: const Text('Next'),
      ),
    ],
  );

  // ── Cell builders ──
  Widget _identity(String title, [String? subtitle, String? tooltip]) => Row(
    children: [
      InitialAvatar(title),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AdminUi.ink,
              ),
            ),
            if (subtitle != null)
              Tooltip(
                message: tooltip ?? subtitle,
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AdminUi.muted),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _text(Object? value) {
    final s = '${value ?? ''}'.trim();
    return Text(
      s.isEmpty ? '—' : s,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 14, color: AdminUi.ink),
    );
  }

  String? _date(Object? value) =>
      value == null ? null : '$value'.split('T').first;

  String _shortId(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}…';

  List<Widget> _cells(Map<String, dynamic> row) {
    switch (widget.section) {
      case 'seekers':
        {
          final id = '${row['id']}';
          return [
            _identity(_title(row), 'ID ${_shortId(id)}', id),
            StatusBadge.status(row['account_status'] as String?),
            _text(row['phone']),
            _text(_date(row['created_at'])),
            _seekerActions(row),
          ];
        }
      case 'companies':
        {
          final location = [row['city'], row['province']]
              .where((v) => v != null && '$v'.trim().isNotEmpty)
              .join(', ');
          return [
            _identity(_title(row)),
            _text(location),
            StatusBadge.status(row['is_active'] == true ? 'active' : 'inactive'),
            _companyActions(row),
          ];
        }
      case 'jobs':
        {
          final company = (row['employers'] as Map?)?['company_name'];
          final arrangement = row['work_arrangement'];
          return [
            _identity(_title(row)),
            _text(company),
            StatusBadge.status(row['status'] as String?),
            _text(arrangement == null ? null : statusLabel(arrangement)),
          ];
        }
      default:
        {
          final applicant =
              ((row['job_seeker_profiles'] as Map?)?['profiles']
                  as Map?)?['full_name'] ??
              'Applicant';
          final applicationId = row['id'] as String?;
          final status = row['status'] as String?;
          final canUpdate =
              widget.section == 'applications' &&
              applicationId != null &&
              status != null &&
              widget.repository is AdminRepository;
          return [
            _identity(_title(row)),
            _text(applicant),
            _text(_date(row['submitted_at'])),
            canUpdate
                ? _ApplicationStatusAction(
                    key: ValueKey(applicationId),
                    status: status,
                    onChanged: (next) async {
                      await (widget.repository as AdminRepository)
                          .updateApplicationStatus(applicationId, next);
                      if (mounted) _refresh();
                    },
                  )
                : StatusBadge.status(status),
          ];
        }
    }
  }

  Widget _companyActions(Map<String, dynamic> row) => Wrap(
    spacing: 8,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton.icon(
        onPressed: row['is_active'] == true
            ? () => _accountDialog(company: row)
            : null,
        icon: const Icon(Icons.person_add_outlined, size: 18),
        label: const Text('Create employer account'),
        style: AdminUi.smallOutlined,
      ),
      IconButton(
        tooltip: 'Edit company',
        icon: const Icon(Icons.edit_outlined, size: 20),
        color: AdminUi.muted,
        onPressed: () => _editCompany(row),
      ),
    ],
  );

  Widget _seekerActions(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final active = row['account_status'] == 'active';
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        OutlinedButton.icon(
          onPressed: () => _accountDialog(seeker: row),
          icon: const Icon(Icons.manage_accounts_outlined, size: 18),
          label: const Text('Manage'),
          style: AdminUi.smallOutlined,
        ),
        OutlinedButton(
          onPressed: _saving.contains(id) ? null : () => _toggleSeeker(row),
          style: active ? AdminUi.dangerOutlined : AdminUi.successOutlined,
          child: Text(active ? 'Suspend' : 'Reactivate'),
        ),
      ],
    );
  }

  /// Same confirm → update → refresh flow as before, moved out of the card.
  Future<void> _toggleSeeker(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final active = row['account_status'] == 'active';
    final action = active ? 'Suspend' : 'Reactivate';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
            style: AdminUi.filledButton,
            child: Text('$action account'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || _saving.contains(id)) return;
    setState(() => _saving.add(id));
    try {
      await widget.repository.setSeekerStatus(
        id,
        active ? 'suspended' : 'active',
      );
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not confirm the change. Refresh to check the account status.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }
}

class _ApplicationStatusAction extends StatefulWidget {
  const _ApplicationStatusAction({
    required this.status,
    required this.onChanged,
    super.key,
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
    if (_options.isEmpty) return StatusBadge.status(_status);
    final options = [_status, ..._options];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AdminUi.tableHead,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminUi.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _status,
          isDense: true,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: Colors.white,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AdminUi.ink,
          ),
          items: [
            for (final value in options)
              DropdownMenuItem(value: value, child: Text(statusLabel(value))),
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
                      const SnackBar(
                        content: Text('Status could not be updated.'),
                      ),
                    );
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
      ),
    );
  }
}
