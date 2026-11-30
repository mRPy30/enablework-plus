import 'dart:async';

import '../widgets/voice_guidance.dart';
import '../widgets/data_refresh.dart';
import '../widgets/account_gesture_guide.dart';
import 'fsl_section_guide.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/career_preview.dart';
import '../models/seeker_workspace.dart';
import '../widgets/workspace_widgets.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({
    required this.preview,
    required this.onOpen,
    this.onBrowseCompanies,
    super.key,
  }) : startWithVoice = false,
       company = null,
       focusSearch = false,
       catalog = null,
       refreshCatalog = null,
       loadJobs = null,
       onAccessLost = null;
  const JobsScreen.authenticated({
    this.company,
    this.onBrowseCompanies,
    this.startWithVoice = false,
    this.focusSearch = false,
    this.catalog,
    this.refreshCatalog,
    required this.loadJobs,
    required this.onOpen,
    required this.onAccessLost,
    super.key,
  }) : preview = null;
  final bool startWithVoice, focusSearch;
  final CareerPreview? preview;
  final CompanyListing? company;
  final VoidCallback? onBrowseCompanies;
  final Future<List<JobListing>>? catalog;
  final Future<List<JobListing>> Function()? refreshCatalog;
  final Future<List<JobListing>> Function()? loadJobs;
  final VoidCallback? onAccessLost;
  final ValueChanged<JobListing> onOpen;
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  final _searchFocus = FocusNode();
  final _search = TextEditingController();
  static const _voice = MethodChannel('enablework_plus/voice_search');
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    if (widget.startWithVoice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _voiceSearch();
      });
    }
  }

  Future<void> _voiceSearch() async {
    if (_listening) return;
    setState(() => _listening = true);
    String? message;
    try {
      final words = (await _voice.invokeMethod<String>('listen'))?.trim();
      if (!mounted || words == null) return;
      if (words.isEmpty) {
        message = 'No words recognized. Try again or type your search.';
      } else {
        _search.value = TextEditingValue(
          text: words,
          selection: TextSelection.collapsed(offset: words.length),
        );
        _announceResults(fromMicrophone: true);
      }
    } on PlatformException catch (error) {
      message =
          error.message ??
          'Voice input unavailable. Tap the microphone to retry.';
    } on MissingPluginException {
      message = 'Voice input unavailable. You can type your search.';
    } finally {
      if (mounted) {
        setState(() => _listening = false);
        if (message != null) {
          unawaited(speakVoice(context, message, automatic: true));
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }
  }

  Timer? _feedback;
  void _announceResults({bool fromMicrophone = false}) {
    _feedback?.cancel();
    if (!fromMicrophone && !VoiceScope.of(context)) return;
    _feedback = Timer(const Duration(milliseconds: 650), () async {
      List<JobListing> jobs;
      try {
        jobs = await _request;
      } catch (_) {
        return; // The list already exposes its retry state.
      }
      if (!mounted ||
          (!fromMicrophone && !VoiceScope.of(context)) ||
          ModalRoute.of(context)?.isCurrent != true ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final count = _matching(jobs).length;
      final filters = [
        workArrangementLabels[_work],
        if (_city != null) _city,
      ].whereType<String>().join(', ');
      final filter = filters.isEmpty ? 'All jobs' : filters;
      await speakVoice(
        context,
        '${fromMicrophone ? _search.text : filter}. $count matching ${count == 1 ? 'opening' : 'openings'}.',
        automatic: true,
      );
    });
  }

  String? _work;
  String? _city;
  bool _showFilters = false;
  Future<List<JobListing>>? _pendingJobs;
  Future<List<JobListing>> get _request => _pendingJobs ??= _load();
  @override
  void didUpdateWidget(JobsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.catalog != oldWidget.catalog ||
        widget.company?.id != oldWidget.company?.id) {
      _pendingJobs = null;
    }
  }

  Future<String> _refresh() async {
    late Future<List<JobListing>> request;
    if (widget.refreshCatalog case final refresh?) {
      request = refresh();
    } else {
      setState(() {
        request = _pendingJobs = _load();
      });
    }
    final count = (await request).length;
    return count == 0
        ? 'No job listings are currently available.'
        : 'Job listings updated. $count available.';
  }

  Future<List<JobListing>> _load() async {
    try {
      return await (widget.catalog ??
          widget.loadJobs?.call() ??
          Future.value(widget.preview!.jobs));
    } on WorkspaceFailure catch (e) {
      if (e.accessLost && mounted) widget.onAccessLost?.call();
      rethrow;
    }
  }

  @override
  void dispose() {
    _feedback?.cancel();
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = FutureBuilder<List<JobListing>>(
      future: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: BusyIndicator(label: 'Loading jobs'));
        }
        if (snapshot.hasError) {
          return JobGuideList(
            enabled: VoiceScope.of(context),
            page: 'Jobs unavailable',
            padding: const EdgeInsets.all(16),
            children: [
              ..._heading(),
              SectionCard(
                title: 'Jobs could not be loaded',
                children: [
                  const Text('Check your connection and try again.'),
                  TextButton(
                    onPressed: () async {
                      try {
                        await _refresh();
                      } catch (_) {}
                    },
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ],
          );
        }
        return _content(context, snapshot.requireData);
      },
    );

    return widget.loadJobs == null
        ? list
        : DataRefresh(
            label: 'Jobs',
            showRefreshButton: false,
            reload: _refresh,
            child: list,
          );
  }

  List<Widget> _heading() {
    final company = widget.company;
    if (company == null) {
      return [
        const CareerHeading('Find a job', icon: Icons.search_rounded),
        if (widget.onBrowseCompanies != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onBrowseCompanies,
              icon: const Icon(Icons.apartment_rounded),
              label: const Text('Browse companies'),
            ),
          ),
        const FslSectionGuide(GuideSection.jobs),
      ];
    }
    return [
      CareerHeading(company.name, icon: Icons.apartment_rounded),
      if (company.location.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(company.location),
        ),
      if (company.description.isNotEmpty)
        SectionCard(
          title: 'About the company',
          children: [Text(company.description)],
        ),
      const CareerHeading('Open jobs', icon: Icons.work_outline_rounded),
      const FslSectionGuide(GuideSection.jobs),
    ];
  }

  Widget _content(BuildContext context, List<JobListing> jobs) {
    final matches = _matching(jobs);
    final cities =
        jobs
            .map((job) => job.city.trim())
            .where((city) => city.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return JobGuideList(
      enabled: VoiceScope.of(context),
      page: widget.company?.name ?? 'Jobs',
      padding: const EdgeInsets.all(16),
      children: [
        ..._heading(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              focusNode: _searchFocus,
              autofocus: widget.focusSearch,
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search jobs',
                hintText: 'Title, company, city or skill',
                prefixIcon: const Icon(Icons.search),
                suffixIcon:
                    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                    ? IconButton(
                        tooltip: 'Search jobs by voice',
                        icon: const Icon(Icons.mic),
                        onPressed: _listening ? null : _voiceSearch,
                      )
                    : null,
              ),
              onChanged: (_) {
                setState(() {});
                _announceResults();
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (matches.isEmpty)
          Semantics(
            liveRegion: true,
            child: SectionCard(
              title: jobs.isEmpty ? 'No open jobs yet' : 'No matching jobs',
              children: [
                Text(
                  jobs.isEmpty
                      ? widget.company != null
                            ? 'This company has no open jobs right now.'
                            : 'Published opportunities will appear here when available.'
                      : 'Try a different search, city, or work arrangement.',
                ),
                if (jobs.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _work = null;
                      _city = null;
                    }),
                    child: const Text('Clear search and filters'),
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.tune),
            label: Text(
              _work == null && _city == null
                  ? 'Work arrangement'
                  : 'Filters: ${_work == null ? _city : '${workArrangementLabels[_work]}${_city == null ? '' : ', $_city'}'}',
            ),
            onPressed: () => setState(() => _showFilters = !_showFilters),
          ),
        ),
        if (_showFilters)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Work arrangement'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in [
                    const MapEntry<String?, String>(null, 'All'),
                    ...workArrangementLabels.entries,
                  ])
                    ChoiceChip(
                      label: Text(option.value),
                      selected: _work == option.key,
                      onSelected: (_) {
                        setState(() => _work = option.key);
                        _announceResults();
                      },
                    ),
                ],
              ),
              if (cities.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('City'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final city in [null, ...cities])
                      ChoiceChip(
                        label: Text(city ?? 'All cities'),
                        selected: _city == city,
                        onSelected: (_) {
                          setState(() => _city = city);
                          _announceResults();
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        if (matches.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${matches.length} ${matches.length == 1 ? 'opening' : 'openings'}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
          for (final job in matches)
            SectionCard(
              title: job.title,
              icon: Icons.business_center_outlined,
              children: [
                Text(
                  job.company,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                _JobFacts(job),
                const Divider(height: 28),
                Text(
                  job.accessibility.firstOrNull ??
                      'Accessibility details not provided.',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      _feedback?.cancel();
                      widget.onOpen(job);
                    },
                    label: Text(
                      'View job',
                      semanticsLabel:
                          'View job: ${job.title} at ${job.company}',
                    ),
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }

  List<JobListing> _matching(List<JobListing> jobs) => jobs
      .where(
        (job) =>
            job.matches(_search.text, _work) &&
            (_city == null || job.city.trim() == _city),
      )
      .toList(growable: false);
}

class _JobFacts extends StatelessWidget {
  const _JobFacts(this.job);
  final JobListing job;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = [
      job.city,
      workArrangementLabels[job.arrangement] ?? job.arrangement,
      jobTypeLabels[job.employment] ?? job.employment,
    ].where((value) => value.trim().isNotEmpty).join(' · ');
    if (facts.isEmpty) return const SizedBox.shrink();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(
            Icons.place_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            facts,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class JobDetails extends StatelessWidget {
  const JobDetails({
    required this.job,
    required this.applied,
    required this.onReview,
    this.onMatch,
    super.key,
  });
  final JobListing job;
  final bool applied;
  final VoidCallback onReview;
  final VoidCallback? onMatch;
  @override
  Widget build(BuildContext context) => JobGuideList(
    enabled: VoiceScope.of(context),
    page: job.id,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
    children: [
      CareerHeading(job.title, icon: Icons.work_outline_rounded),
      if (androidVoice)
        VoiceActions(
          'Read job details aloud',
          [
            job.title,
            job.company,
            job.city,
            workArrangementLabels[job.arrangement] ?? job.arrangement,
            jobTypeLabels[job.employment] ?? job.employment,
            job.description,
            if (job.qualifications.isNotEmpty)
              'Qualifications: ${job.qualifications}',
            if (job.requiredSkills.isNotEmpty)
              'Required skills: ${job.requiredSkills.join(', ')}',
            if (job.accessibility.isNotEmpty)
              'Workplace accessibility: ${job.accessibility.join('. ')}',
            if (job.deadline != null)
              'Apply before ${MaterialLocalizations.of(context).formatFullDate(job.deadline!.toLocal())}',
          ].where((s) => s.trim().isNotEmpty).join('. '),
        ),
      const FslSectionGuide(GuideSection.job),
      Text(job.company, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      _JobFacts(job),
      const SizedBox(height: 24),
      SectionCard(
        title: 'About the role',
        icon: Icons.subject_rounded,
        children: [Text(job.description)],
      ),
      if (job.qualifications.isNotEmpty)
        SectionCard(
          title: 'Qualifications',
          children: [Text(job.qualifications)],
        ),
      if (job.requiredSkills.isNotEmpty)
        SectionCard(
          title: 'Required skills',
          children: [Text(job.requiredSkills.join(', '))],
        ),
      if (job.deadline != null)
        Text(
          'Apply before ${MaterialLocalizations.of(context).formatFullDate(job.deadline!.toLocal())}',
        ),
      SectionCard(
        title: 'Workplace accessibility',
        children: [
          if (job.accessibility.isEmpty)
            const Text('Accessibility details not provided.'),
          for (final item in job.accessibility)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('•  $item'),
            ),
        ],
      ),
      if (onMatch != null)
        OutlinedButton.icon(
          onPressed: () {
            stopVoice();
            onMatch!();
          },
          icon: const Icon(Icons.auto_awesome_outlined),
          label: const Text('Check job fit'),
        ),
      if (onMatch != null) const SizedBox(height: 10),
      FilledButton(
        onPressed: applied || !job.acceptingApplications
            ? null
            : () {
                stopVoice();
                onReview();
              },
        child: Text(
          applied
              ? 'Application recorded'
              : !job.acceptingApplications
              ? 'Applications closed'
              : 'Review application',
        ),
      ),
    ],
  );
}

class ApplicationReview extends StatefulWidget {
  const ApplicationReview({
    required this.job,
    required this.resumes,
    required this.onManage,
    required this.onConfirm,
    this.authenticated = false,
    this.busy = false,
    this.uncertain = false,
    this.message,
    this.onCheckStatus,
    super.key,
  });
  final JobListing job;
  final List<ResumeRecord> resumes;
  final VoidCallback onManage;
  final ValueChanged<String> onConfirm;
  final bool authenticated, busy, uncertain;
  final String? message;
  final VoidCallback? onCheckStatus;
  @override
  State<ApplicationReview> createState() => _ApplicationReviewState();
}

class _ApplicationReviewState extends State<ApplicationReview> {
  String? _id;
  @override
  void initState() {
    super.initState();
    _id = widget.resumes
        .where((r) => r.isCurrent && r.canSelect)
        .firstOrNull
        ?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.authenticated ||
          widget.uncertain ||
          widget.busy ||
          !VoiceScope.of(context) ||
          ModalRoute.of(context)?.isCurrent != true ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final next = widget.resumes.any((r) => r.canSelect)
          ? 'Review your resume before submitting.'
          : 'Use Manage resumes to add your resume.';
      speakVoice(
        context,
        'Review application. ${widget.job.title} at ${widget.job.company}. Nothing has been submitted. $next',
        automatic: true,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.resumes.where((r) => r.canSelect);
    final selected = ready.any((r) => r.id == _id) ? _id : null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        const CareerHeading('Review application'),
        const FslSectionGuide(GuideSection.review),
        SectionCard(
          title: widget.job.title,
          children: [Text(widget.job.company), Text(widget.job.city)],
        ),
        SectionCard(
          title: 'Choose a resume',
          children: [
            if (ready.isEmpty)
              const Text('Add an available resume before continuing.'),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (v) {
                if (!widget.busy) setState(() => _id = v);
              },
              child: Column(
                children: [
                  for (final r in ready)
                    RadioListTile<String>(
                      value: r.id,
                      title: Text(r.title),
                      subtitle: r.isCurrent
                          ? const Text('Current resume')
                          : null,
                    ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: widget.busy ? null : widget.onManage,
              icon: const Icon(Icons.folder_open),
              label: const Text('Manage resumes'),
            ),
          ],
        ),
        Text(
          widget.authenticated
              ? 'Your selected resume will be attached to your application for administrator review.'
              : 'This application is saved for this session only and will not be sent to an employer.',
        ),
        if (widget.message != null)
          Semantics(liveRegion: true, child: Text(widget.message!)),
        if (widget.busy) const BusyIndicator(label: 'Checking application'),
        if (widget.uncertain)
          OutlinedButton(
            onPressed: widget.busy ? null : widget.onCheckStatus,
            child: const Text('Check application status'),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: selected == null || widget.busy || widget.uncertain
              ? null
              : () => widget.onConfirm(selected),
          child: Text(
            widget.authenticated ? 'Submit application' : 'Save application',
          ),
        ),
      ],
    );
  }
}
