import 'fsl_section_guide.dart';

import 'package:flutter/material.dart';

import '../services/resume_scan_repository.dart';
import '../widgets/workspace_widgets.dart';

class ResumeScanScreen extends StatefulWidget {
  const ResumeScanScreen({
    required this.resumeId,
    required this.repository,
    super.key,
  });
  final String resumeId;
  final ResumeScanRepository repository;

  @override
  State<ResumeScanScreen> createState() => _ResumeScanScreenState();
}

class _ResumeScanScreenState extends State<ResumeScanScreen> {
  Future<ResumeScanResult>? _scan;

  void _startScan() {
    final request = Future<ResumeScanResult>.sync(
      () => widget.repository.scanResume(widget.resumeId),
    );
    // Start observing immediately so a fast repository failure is rendered by
    // FutureBuilder instead of surfacing as an unhandled asynchronous error.
    request.then<void>((_) {}, onError: (error, stackTrace) {});
    setState(() {
      _scan = request;
    });
  }

  Widget _list(String title, List<String> values) => SectionCard(
    title: title,
    children: values.isEmpty
        ? [const Text('No findings were returned.')]
        : [
            for (final value in values)
              ListTile(contentPadding: EdgeInsets.zero, title: Text(value)),
          ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Resume scan results')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'This review provides writing and accessibility suggestions. It is not a hiring decision or a protected-characteristic assessment.',
        ),
        const SizedBox(height: 16),
        if (_scan == null)
          SectionCard(
            title: 'Start a secure resume scan',
            children: [
              const Text(
                'Only the PDF you selected is sent to the secure app service for this review. Your resume stays private in your account. The suggestions may be incomplete and should be reviewed by you.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _startScan,
                child: const Text('Start secure resume scan'),
              ),
            ],
          )
        else
          FutureBuilder<ResumeScanResult>(
            future: _scan,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const BusyIndicator(
                  label: 'Reviewing your resume securely',
                );
              }
              if (snapshot.hasError) {
                return SectionCard(
                  title: 'Scan unavailable',
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(resumeScanFailure(snapshot.error!).message),
                    ),
                    TextButton(
                      onPressed: _startScan,
                      child: const Text('Try again'),
                    ),
                  ],
                );
              }
              final result = snapshot.requireData;
              return Column(
                children: [
                  _list('Strengths', result.strengths),
                  _list('Missing sections', result.missingSections),
                  _list('Detected skills', result.skills),
                  _list('Readability notes', result.readabilityNotes),
                  _list('Accessibility notes', result.accessibilityNotes),
                ],
              );
            },
          ),
        const FslSectionGuide(GuideSection.scan),
      ],
    ),
  );
}
