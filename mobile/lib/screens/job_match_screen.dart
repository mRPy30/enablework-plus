import 'fsl_section_guide.dart';
import '../widgets/account_gesture_guide.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/job_match_repository.dart';
import '../widgets/workspace_widgets.dart';

class JobMatchScreen extends StatefulWidget {
  const JobMatchScreen({
    required this.jobId,
    required this.jobTitle,
    required this.repository,
    this.voiceGuide = false,
    super.key,
  });
  final bool voiceGuide;
  final String jobId;
  final String jobTitle;
  final JobMatchRepository repository;
  @override
  State<JobMatchScreen> createState() => _JobMatchScreenState();
}

class _JobMatchScreenState extends State<JobMatchScreen> {
  static const _tts = MethodChannel('enablework_plus/tts');
  bool _speaking = false;
  Future<JobMatchResult>? _request;

  void _startReview() {
    final request = Future<JobMatchResult>.sync(
      () => widget.repository.matchJob(widget.jobId),
    );
    request.then<void>((_) {}, onError: (error, stackTrace) {});
    setState(() {
      _request = request;
    });
    if (widget.voiceGuide) {
      unawaited(
        _tts
            .invokeMethod<void>('speak', {
              'text': 'Reviewing job fit securely. Please wait.',
              'automatic': true,
            })
            .catchError((Object _) {}),
      );
    }
    request.then<void>(
      (_) => _stopReading(),
      onError: (Object error, StackTrace stackTrace) => _stopReading(),
    );
  }

  @override
  void dispose() {
    _stopReading();
    super.dispose();
  }

  Future<void> _stopReading() async {
    try {
      await _tts.invokeMethod<void>('stop');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<void> _readAloud(JobMatchResult result) async {
    if (_speaking) {
      await _stopReading();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    final text = [
      '${result.skillsOnly ? 'Skills comparison' : 'AI job fit review'}. ${result.summary}',
      'Matched skills. ${result.matchedSkills.join('. ')}',
      'Skills to check. ${result.skillGaps.join('. ')}',
      'Accessibility considerations. ${result.accessibilityConsiderations.join('. ')}',
    ].join(' ');
    try {
      await _tts.invokeMethod<void>('speak', {'text': text});
      if (mounted) setState(() => _speaking = true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Read aloud is unavailable on this device.'),
          ),
        );
      }
    }
  }

  Widget _list(String title, List<String> values) => SectionCard(
    title: title,
    children: values.isEmpty
        ? [const Text('No items returned.')]
        : [
            for (final value in values)
              ListTile(contentPadding: EdgeInsets.zero, title: Text(value)),
          ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Job fit review')),
    body: JobGuideList(
      enabled: widget.voiceGuide,
      page: widget.jobId,
      padding: const EdgeInsets.all(16),
      children: [
        CareerHeading(
          'Selected job: ${widget.jobTitle}',
          icon: Icons.work_outline,
        ),
        if (_request == null)
          SectionCard(
            title: 'Compare your profile with this job',
            icon: Icons.work_outline,
            children: [
              const Text(
                'When you start, AI compares this posting with your saved profile, including skills, work preferences and any accommodation notes you entered. You’ll see matching skills and requirements to check as you decide whether to apply.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _startReview,
                child: const Text('Compare profile with job'),
              ),
            ],
          )
        else
          FutureBuilder<JobMatchResult>(
            future: _request,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Semantics(
                  liveRegion: true,
                  label: 'Reviewing job fit securely. Please wait.',
                  child: const BusyIndicator(
                    label: 'Reviewing job fit securely',
                  ),
                );
              }
              if (snapshot.hasError) {
                return SectionCard(
                  title: 'Job matching unavailable',
                  icon: Icons.cloud_off_outlined,
                  children: [
                    Text(jobMatchFailure(snapshot.error!).message),
                    TextButton(
                      onPressed: _startReview,
                      child: const Text('Try again'),
                    ),
                  ],
                );
              }
              final result = snapshot.requireData;
              return Column(
                children: [
                  if (result.skillsOnly)
                    const SectionCard(
                      title: 'Skills comparison',
                      icon: Icons.compare_arrows_rounded,
                      children: [
                        Text(
                          'The AI review is unavailable. This comparison uses the skills listed in your profile and the posting.',
                        ),
                      ],
                    ),
                  SectionCard(
                    title: 'Listen to this review',
                    icon: Icons.volume_up_outlined,
                    children: [
                      const Text(
                        'Your phone will read this result aloud. No microphone or recording is used.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _readAloud(result),
                        icon: Icon(
                          _speaking ? Icons.stop : Icons.volume_up,
                          size: 28,
                        ),
                        label: Text(
                          _speaking ? 'Stop reading' : 'Read results aloud',
                        ),
                      ),
                    ],
                  ),
                  _list('Summary', [result.summary]),
                  _list('Matched skills', result.matchedSkills),
                  _list(
                    result.skillsOnly
                        ? 'Listed job skills missing from your profile'
                        : 'Skills to check',
                    result.skillGaps,
                  ),
                  _list(
                    result.skillsOnly
                        ? 'Accessibility listed by the employer'
                        : 'Accessibility considerations',
                    result.accessibilityConsiderations,
                  ),
                ],
              );
            },
          ),
        const FslSectionGuide(GuideSection.fit),
      ],
    ),
  );
}
