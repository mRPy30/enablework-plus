import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/career_preview.dart';
import '../widgets/voice_guidance.dart';

class ApplicationReceiptScreen extends StatefulWidget {
  const ApplicationReceiptScreen({
    super.key,
    required this.job,
    required this.onViewApplications,
  });
  final JobListing job;
  final VoidCallback onViewApplications;

  @override
  State<ApplicationReceiptScreen> createState() =>
      _ApplicationReceiptScreenState();
}

class _ApplicationReceiptScreenState extends State<ApplicationReceiptScreen> {
  static const sound = MethodChannel('enablework_plus/application_feedback');
  static const nextSteps =
      'The employer may contact you about next steps. You can check your status anytime in Applications.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _confirm());
  }

  bool get active =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _confirm() async {
    if (!active || !androidVoice) return;
    try {
      // Android applies the device's touch-feedback setting.
      await HapticFeedback.lightImpact();
    } on PlatformException {
      // The visual confirmation and speech are available without vibration.
    } on MissingPluginException {
      // Optional on devices without haptic support.
    }
    if (!active) return;
    try {
      await sound.invokeMethod<void>('playSuccess');
    } on PlatformException {
      // Continue to speech when audio playback is unavailable.
    } on MissingPluginException {
      // Continue to speech on platforms without this sound.
    }
    if (active && VoiceScope.of(context)) {
      await speakVoice(
        context,
        'Your application has been submitted successfully. $nextSteps',
        automatic: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = widget.job.title.trim();
    final company = widget.job.company.trim();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  child: const Icon(Icons.check_rounded),
                ),
                const SizedBox(height: 16),
                Semantics(
                  container: true,
                  header: true,
                  liveRegion: !VoiceScope.of(context),
                  child: Text(
                    'Application submitted successfully!',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (title.isNotEmpty || company.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (title.isNotEmpty) title,
                      if (company.isNotEmpty) company,
                    ].join(' at '),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
                const SizedBox(height: 12),
                const Text(nextSteps),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: widget.onViewApplications,
                  icon: const Icon(Icons.assignment_outlined),
                  label: const Text('View My Applications'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
