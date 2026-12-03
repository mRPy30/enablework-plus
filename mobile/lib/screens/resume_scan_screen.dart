import 'fsl_section_guide.dart';

import 'package:flutter/material.dart';

import '../services/resume_scan_repository.dart';
import '../widgets/workspace_widgets.dart';

class ResumeScanScreen extends StatefulWidget {
  const ResumeScanScreen({
    required this.resumeId,
    required this.resumeTitle,
    required this.repository,
    super.key,
  });
  final String resumeId;
  final String resumeTitle;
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

  Widget _list(String title, IconData icon, List<String> values) => SectionCard(
    title: title,
    icon: icon,
    children: values.isEmpty
        ? [const Text('No findings were returned.')]
        : [
            for (final value in values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(value),
              ),
          ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Resume PDF review')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CareerHeading(
          'Selected resume: ${widget.resumeTitle}',
          icon: Icons.description_outlined,
        ),
        if (_scan == null)
          SectionCard(
            title: 'Get feedback on this PDF',
            icon: Icons.document_scanner_outlined,
            children: [
              const Text(
                'When you start, the selected PDF is sent for AI review. You’ll see which skills the document mentions, which sections may be missing, and suggestions for making it easier to read. Only you can view this review in your account.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _startScan,
                child: const Text('Scan this PDF'),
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
                  icon: Icons.cloud_off_outlined,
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
                  _list(
                    'Strengths',
                    Icons.check_circle_outline,
                    result.strengths,
                  ),
                  _list(
                    'Missing sections',
                    Icons.playlist_add_rounded,
                    result.missingSections,
                  ),
                  _list('Detected skills', Icons.work_outline, result.skills),
                  _list(
                    'Readability notes',
                    Icons.notes_rounded,
                    result.readabilityNotes,
                  ),
                  _list(
                    'Accessibility notes',
                    Icons.accessibility_new,
                    result.accessibilityNotes,
                  ),
                ],
              );
            },
          ),
        const FslSectionGuide(GuideSection.scan),
      ],
    ),
  );
}
