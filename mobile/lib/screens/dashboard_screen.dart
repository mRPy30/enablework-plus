import '../widgets/account_gesture_guide.dart';
import '../widgets/voice_guidance.dart';
import '../widgets/data_refresh.dart';
import 'fsl_section_guide.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../models/career_preview.dart';
import '../models/seeker_workspace.dart';
import '../widgets/workspace_widgets.dart';
import '../widgets/welcome_guide.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    required this.data,
    required this.openTab,
    required this.openResumes,
    required this.openJob,
    this.startSearch,
    this.openCompanies,
    this.openSignSupport,
    this.demoJobs,
    super.key,
  }) : publishedJobs = null,
       retryJobs = null,
       refreshHome = null;
  const DashboardScreen.authenticated({
    this.openCompanies,
    this.publishedJobs,
    this.retryJobs,
    this.refreshHome,
    this.openJob,
    this.startSearch,
    this.openSignSupport,
    required this.data,
    required this.openTab,
    required this.openResumes,
    super.key,
  }) : demoJobs = null;

  final Future<List<JobListing>>? publishedJobs;
  final VoidCallback? retryJobs;
  final Future<String> Function()? refreshHome;
  final VoidCallback? openSignSupport;
  final VoidCallback? openCompanies;
  final void Function(bool voice)? startSearch;
  final SeekerWorkspace data;
  final VoidCallback openResumes;
  final ValueChanged<int> openTab;
  final ValueChanged<JobListing>? openJob;
  // Null in the authenticated app; an empty demo catalog is a distinct state.
  final List<JobListing>? demoJobs;

  @override
  Widget build(BuildContext context) {
    final jobs = demoJobs;
    final colors = Theme.of(context).colorScheme;
    final fullName = (data.profile.fields['full_name'] ?? '').trim();
    final firstName = fullName.isEmpty
        ? ''
        : fullName.split(RegExp(r'\s+')).first;
    final applicationOverview = <Widget>[
      const _Heading('Application overview'),
      SectionCard(
        borderless: true,
        title: data.totalApplications == 1
            ? '1 total application'
            : '${data.totalApplications} total applications',
        children: [
          if (data.totalApplications == 0)
            Text(
              jobs == null
                  ? 'Your application activity will appear here after you apply.'
                  : 'Your saved applications will appear here.',
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final status in applicationStatusLabels.entries)
                  if ((data.applicationCounts[status.key] ?? 0) > 0)
                    Chip(
                      label: Text(
                        '${status.value}: ${data.applicationCounts[status.key]}',
                      ),
                    ),
              ],
            ),
          const SizedBox(height: 8),
          _Link('See all applications', () => openTab(2)),
        ],
      ),
    ];
    final accessibilityActions = <Widget>[
      if (openSignSupport != null &&
          data.preferences.accessibilityNeeds.any(
            const {'hearing', 'speech'}.contains,
          ))
        FilledButton.icon(
          onPressed: openSignSupport,
          icon: const Icon(Icons.sign_language_outlined),
          label: const Text('Filipino Sign Language'),
        ),
      if (startSearch != null &&
          data.preferences.accessibilityNeeds.any(
            const {'visual', 'mobility'}.contains,
          ) &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android)
        FilledButton.icon(
          onPressed: () => startSearch!(true),
          icon: const Icon(Icons.mic),
          label: const Text('Search jobs by voice'),
        ),
      if (startSearch != null &&
          data.preferences.accessibilityNeeds.any(
            const {'hearing', 'speech'}.contains,
          ))
        OutlinedButton.icon(
          onPressed: () => startSearch!(false),
          icon: const Icon(Icons.keyboard),
          label: const Text('Type a job search'),
        ),
      if (data.preferences.accessibilityNeeds.any(
        const {'learning', 'intellectual', 'psychosocial'}.contains,
      ))
        SectionCard(
          title: 'One step at a time',
          children: [
            const Text(
              'Start with a job title. Open one listing to read what the employer needs.',
            ),
            TextButton(
              onPressed: () => openTab(1),
              child: const Text('Browse jobs'),
            ),
          ],
        ),
    ];
    final list = JobGuideList(
      enabled: VoiceScope.of(context),
      page: 'Home',
      key: const PageStorageKey('seeker-dashboard'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _HomeVoiceGreeting(
          name: firstName,
          previewJobs: jobs,
          publishedJobs: publishedJobs,
        ),
        WelcomeGuide(name: firstName, showInlineSigner: false),
        const SizedBox(height: 12),
        const FslSectionGuide(GuideSection.home),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () =>
              startSearch != null ? startSearch!(false) : openTab(1),
          icon: const Icon(Icons.search),
          label: const Text('Search jobs, companies or skills'),
          style: FilledButton.styleFrom(
            elevation: MediaQuery.highContrastOf(context) ? 0 : 2,
            shadowColor: colors.shadow.withValues(alpha: .14),
            backgroundColor: colors.surface,
            foregroundColor: colors.onSurface,
            iconColor: colors.primary,
            side: BorderSide(color: colors.outlineVariant),
            alignment: Alignment.centerLeft,
            minimumSize: const Size.fromHeight(56),
          ),
        ),
        if (openCompanies != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: openCompanies,
            icon: const Icon(Icons.apartment_rounded),
            label: const Text('Browse companies'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              alignment: Alignment.centerLeft,
            ),
          ),
        ],
        const SizedBox(height: 24),

        if (accessibilityActions.isNotEmpty) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: accessibilityActions,
          ),
          const SizedBox(height: 24),
        ],
        if (jobs != null || publishedJobs != null) ...[
          _LatestJobs(
            preview: jobs,
            published: publishedJobs,
            retry: retryJobs,
            openJob: openJob ?? (_) => openTab(1),
            browse: () => openTab(1),
          ),
          const SizedBox(height: 24),
        ],
        _ProfileCard(
          data: data,
          authenticated: jobs == null,
          edit: () => openTab(3),
        ),
        const _Heading('Quick actions'),
        LayoutBuilder(
          builder: (context, box) {
            final twoColumns =
                box.maxWidth >= 320 &&
                MediaQuery.textScalerOf(context).scale(14) <= 20;
            final width = twoColumns ? (box.maxWidth - 16) / 2 : box.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final (icon, label, action)
                    in <(IconData, String, VoidCallback)>[
                      (Icons.search, 'Find jobs', () => openTab(1)),
                      (
                        Icons.assignment_outlined,
                        'My applications',
                        () => openTab(2),
                      ),
                      (
                        Icons.description_outlined,
                        'Manage resumes',
                        openResumes,
                      ),
                    ])
                  SizedBox(
                    width: width,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        minimumSize: const Size(0, 56),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        side: BorderSide.none,
                        backgroundColor: icon == Icons.assignment_outlined
                            ? colors.secondaryContainer
                            : icon == Icons.description_outlined
                            ? colors.tertiaryContainer
                            : colors.primaryContainer,
                        foregroundColor: icon == Icons.assignment_outlined
                            ? colors.onSecondaryContainer
                            : icon == Icons.description_outlined
                            ? colors.onTertiaryContainer
                            : colors.onPrimaryContainer,
                      ),
                      onPressed: action,
                      child: Row(
                        children: [
                          Icon(icon, size: 22),
                          const SizedBox(width: 9),
                          Flexible(child: Text(label)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        ...applicationOverview,
        if (jobs == null && publishedJobs == null) ...[
          const _Heading('Latest jobs'),
          SectionCard(
            borderless: true,
            title: 'Find your next role',
            children: [
              const Text(
                'Explore openings and compare work arrangements, skills and accessibility details.',
              ),
              _Link('See all jobs', () => openTab(1)),
            ],
          ),
        ],
      ],
    );
    final reload = refreshHome;
    return reload == null
        ? list
        : DataRefresh(
            label: 'Home',
            reload: reload,
            showRefreshButton: false,
            child: list,
          );
  }
}

/// Waits for the actual job catalog before speaking a single, short home
/// orientation. The state lives with Home, not the catalog widget, so refreshes
/// and rebuilds cannot repeat a greeting unexpectedly.
class _HomeVoiceGreeting extends StatefulWidget {
  const _HomeVoiceGreeting({
    required this.name,
    required this.previewJobs,
    required this.publishedJobs,
  });

  final String name;
  final List<JobListing>? previewJobs;
  final Future<List<JobListing>>? publishedJobs;

  @override
  State<_HomeVoiceGreeting> createState() => _HomeVoiceGreetingState();
}

class _HomeVoiceGreetingState extends State<_HomeVoiceGreeting> {
  String? _guidance;
  bool _announced = false;
  Future<List<JobListing>>? _observedCatalog;

  @override
  void initState() {
    super.initState();
    // VoiceScope is an inherited setting, so wait until this widget is in the
    // tree before deciding whether an automatic announcement is appropriate.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadGreeting();
    });
  }

  @override
  void didUpdateWidget(covariant _HomeVoiceGreeting oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A catalog refresh changes the count, but it must not replay an
    // unsolicited greeting after the user has started using Home.
    if (oldWidget.previewJobs != widget.previewJobs ||
        oldWidget.publishedJobs != widget.publishedJobs) {
      _loadGreeting();
    }
  }

  void _loadGreeting() {
    if (widget.previewJobs case final jobs?) {
      _ready(jobs);
      return;
    }
    final catalog = widget.publishedJobs;
    if (catalog == null || identical(catalog, _observedCatalog)) return;
    _observedCatalog = catalog;
    catalog.then(_ready, onError: (_, _) => _unavailable());
  }

  String _messageFor(int count) {
    final greeting = widget.name.isEmpty
        ? 'Hello! I hope you are doing well today.'
        : 'Hello, ${widget.name}! I hope you are doing well today.';
    final opportunities = count == 0
        ? 'There are currently no available job postings. You can check again later.'
        : 'We currently have $count ${count == 1 ? 'job opportunity' : 'job opportunities'} available for you.';
    return '$greeting $opportunities You are on the Home screen. You can search for jobs or explore quick actions. Quick actions include Find jobs, My applications, and Manage resumes.';
  }

  void _ready(List<JobListing> jobs) {
    if (!mounted) return;
    final message = _messageFor(jobs.length);
    setState(() => _guidance = message);
    _announceOnce(message);
  }

  void _unavailable() {
    if (!mounted) return;
    final greeting = widget.name.isEmpty
        ? 'Hello! I hope you are doing well today.'
        : 'Hello, ${widget.name}! I hope you are doing well today.';
    final message =
        '$greeting You are on the Home screen. Job opportunities are temporarily unavailable. You can search for jobs or explore quick actions.';
    setState(() => _guidance = message);
    _announceOnce(message);
  }

  void _announceOnce(String message) {
    if (_announced || !VoiceScope.of(context)) return;
    _announced = true;
    final greeting = widget.name.isEmpty
        ? 'Hello! I hope you are doing well today.'
        : 'Hello, ${widget.name}! I hope you are doing well today.';
    final countAndGuide = message.substring(greeting.length).trim();
    speakVoiceSequence(context, [greeting, countAndGuide], automatic: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final message = _guidance;
    if (message != null) _announceOnce(message);
  }

  @override
  Widget build(BuildContext context) {
    final message = _guidance;
    if (message == null || !VoiceScope.of(context)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        label: 'Home voice guidance is ready.',
        child: VoiceActions('Repeat Home guidance', message),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.data,
    required this.authenticated,
    required this.edit,
  });
  final bool authenticated;
  final SeekerWorkspace data;
  final VoidCallback edit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final name = data.profile.fields['full_name']!.trim();
    final parts = name.split(RegExp(r'\s+'));
    final initials = name.isEmpty
        ? null
        : (parts.first.characters.first +
                  (parts.length > 1 ? parts.last.characters.first : ''))
              .toUpperCase();
    final percent = data.profile.completionPercent;
    final headline = data.profile.fields['headline']!.trim();
    final location =
        [data.profile.fields['city'], data.profile.fields['province']]
            .whereType<String>()
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .join(', ');
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ExcludeSemantics(
                        child: CircleAvatar(
                          backgroundColor: colors.primaryContainer,
                          foregroundColor: colors.onPrimaryContainer,
                          child: initials == null
                              ? const Icon(Icons.person_outline)
                              : Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(initials),
                                  ),
                                ),
                        ),
                      ),
                      if (authenticated && location.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            location,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                      if (!authenticated)
                        ExcludeSemantics(
                          child: Icon(
                            Icons.notifications_none_outlined,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      name.isEmpty && authenticated
                          ? 'Welcome back'
                          : 'Welcome, ${name.isEmpty ? 'job seeker' : name}',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (headline.isNotEmpty)
                    Text(
                      headline,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 20,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Profile readiness',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '$percent% complete',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: percent / 100,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                  semanticsLabel: 'Profile completeness',
                  semanticsValue: '$percent%',
                ),
                const SizedBox(height: 10),
                Text(
                  percent == 100 ? 'Your profile is complete.' : 'Add your skills and background to complete your profile.',
                ),
                FilledButton.tonal(
                  onPressed: edit,
                  child: Text(
                    authenticated && percent < 100
                        ? 'Complete profile'
                        : 'Edit profile',
                  ),
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        data.currentResume == null
                            ? 'No current resume selected.'
                            : 'Current resume: ${data.currentResume!.title}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LatestJobs extends StatefulWidget {
  const _LatestJobs({
    required this.preview,
    required this.published,
    required this.retry,
    required this.openJob,
    required this.browse,
  });

  final List<JobListing>? preview;
  final Future<List<JobListing>>? published;
  final VoidCallback? retry;
  final ValueChanged<JobListing> openJob;
  final VoidCallback browse;

  @override
  State<_LatestJobs> createState() => _LatestJobsState();
}

enum _HomeSort {
  newest('Newest first'),
  title('Job title A–Z');

  const _HomeSort(this.label);
  final String label;
}

class _LatestJobsState extends State<_LatestJobs>
    with AutomaticKeepAliveClientMixin {
  var sort = _HomeSort.newest;
  @override
  bool get wantKeepAlive => true;

  Widget _list(List<JobListing> jobs) {
    // The published catalog arrives in publication order, newest first.
    final ordered = jobs.toList();
    if (sort == _HomeSort.title) {
      ordered.sort((a, b) {
        final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return byTitle == 0 ? a.id.compareTo(b.id) : byTitle;
      });
    }
    if (ordered.isEmpty) {
      return Text(
        widget.preview == null
            ? 'No published jobs available right now.'
            : 'No sample listings available.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final job in ordered.take(2))
          _JobCard(
            job: job,
            sample: widget.preview != null,
            open: () => widget.openJob(job),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Latest jobs',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            PopupMenuButton<_HomeSort>(
              tooltip: 'Sort latest jobs',
              initialValue: sort,
              onSelected: (value) => setState(() => sort = value),
              itemBuilder: (_) => [
                for (final value in _HomeSort.values)
                  CheckedPopupMenuItem(
                    value: value,
                    checked: sort == value,
                    child: Text(value.label),
                  ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort, size: 20),
                    const SizedBox(width: 6),
                    Flexible(child: Text(sort.label)),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.preview case final preview?)
          _list(preview)
        else
          FutureBuilder<List<JobListing>>(
            future: widget.published,
            builder: (_, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const BusyIndicator(label: 'Loading latest jobs');
              }
              if (snapshot.hasError) {
                return SectionCard(
                  title: 'Latest jobs could not be loaded',
                  children: [
                    TextButton.icon(
                      onPressed: widget.retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  ],
                );
              }
              return _list(snapshot.requireData);
            },
          ),
        _Link('See all jobs', widget.browse),
      ],
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, required this.open, required this.sample});
  final bool sample;
  final JobListing job;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final accessibility = job.accessibility
        .where((s) => s.trim().isNotEmpty)
        .join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sample) ...[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'Sample listing',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Semantics(
              header: true,
              child: Text(job.title, style: theme.textTheme.titleLarge),
            ),
            Text(
              [job.company, job.city].where((s) => s.isNotEmpty).join(' · '),
            ),
            const SizedBox(height: 4),
            Text(
              [
                jobTypeLabels[job.employment],
                workArrangementLabels[job.arrangement],
              ].nonNulls.join(' · '),
              style: theme.textTheme.labelLarge,
            ),
            const Divider(height: 20),
            Text(
              'Workplace accessibility: ${accessibility.isEmpty ? 'Not provided' : accessibility}',
            ),
            _Link('View job details', open),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 22, 0, 10),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.action);
  final String label;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: action,
      icon: const Icon(Icons.arrow_forward, size: 18),
      iconAlignment: IconAlignment.end,
      label: Text(label),
    ),
  );
}
