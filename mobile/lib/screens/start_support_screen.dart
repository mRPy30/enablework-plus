import '../widgets/voice_panel.dart';
import '../widgets/automatic_voice.dart';
import '../widgets/touch_haptics.dart';
import '../widgets/voice_guidance.dart';
import 'fsl_section_guide.dart';
import '../widgets/welcome_guide.dart';
import 'accessibility_screen.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:async';

enum StartSupport {
  reading('Larger text and stronger contrast'),
  touch('Larger buttons'),
  calm('Reduce animations'),
  accountVoice('Voice guide for sign-in and registration'),
  explore('Touch exploration'),
  directTouch('Direct touch');

  const StartSupport(this.label);
  final String label;
}

class StartPreferences {
  static const _key = 'enablework.device.start_support.v1';
  static const _storage = FlutterSecureStorage();

  static Future<Set<StartSupport>?> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    return StartSupport.values
        .where((s) => raw.split(',').contains(s.name))
        .toSet();
  }

  static Future<void> save(Set<StartSupport> choices) =>
      _storage.write(key: _key, value: choices.map((s) => s.name).join(','));
}

class StartSupportScreen extends StatefulWidget {
  const StartSupportScreen({
    required this.choices,
    required this.change,
    required this.finish,
    required this.touchExploration,
    super.key,
  });
  final Set<StartSupport> choices;
  final ValueChanged<Set<StartSupport>> change;
  final Future<void> Function() finish;
  final bool touchExploration;
  @override
  State<StartSupportScreen> createState() => _StartSupportScreenState();
}

/// Shown after the logo on every cold start. It is intentionally a small
/// decision point rather than a second preferences flow: Yes opens the
/// existing controls, while No preserves the user's saved choices and enters
/// the app immediately.
class StartDisplayPrompt extends StatefulWidget {
  const StartDisplayPrompt({
    required this.onModify,
    required this.onContinue,
    super.key,
  });

  final VoidCallback onModify;
  final VoidCallback onContinue;

  @override
  State<StartDisplayPrompt> createState() => _StartDisplayPromptState();
}

class _StartDisplayPromptState extends State<StartDisplayPrompt>
    with AutomaticVoice<StartDisplayPrompt> {
  static const _speech = MethodChannel('enablework_plus/tts');
  bool _listening = false;
  Timer? _automaticRead;

  static const _message =
      'Welcome to EnableWork Plus. Do you want to modify display and actions? Choose Yes to make changes, or No to continue.';

  @override
  void initState() {
    super.initState();
    scheduleVoice(_answerWithVoice);
    // Give Android speech a moment to initialize while keeping controls active.
    _automaticRead = Timer(
      const Duration(milliseconds: 1200),
      () => _read(automatic: true),
    );
  }

  @override
  void dispose() {
    _automaticRead?.cancel();
    super.dispose();
  }

  Future<void> _read({bool automatic = false}) async {
    _automaticRead?.cancel();
    try {
      await _speech.invokeMethod<void>('speak', {
        'text': _message,
        'automatic': automatic,
      });
    } on PlatformException {
      if (mounted && !automatic) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Read aloud is unavailable.')),
        );
      }
    } on MissingPluginException {
      return;
    }
  }

  Future<void> _answerWithVoice() async {
    cancelAutomaticVoice();
    if (_listening) return;
    _automaticRead?.cancel();
    setState(() => _listening = true);
    try {
      final words = (await listenWithAssistant(context, {
        'screenDelayElapsed': true,
        'prompt': 'Say yes to modify display and actions, or no to continue.',
      }))?.toLowerCase().trim();
      if (!mounted || words == null || words.isEmpty) return;
      if (RegExp(r"\b(no|continue|skip|hindi|wag|huwag|don't|do not)\b")
          .hasMatch(words)) {
        widget.onContinue();
      } else if (RegExp(r'\b(yes|oo|modify|change|accessibility)\b')
          .hasMatch(words)) {
        widget.onModify();
      } else {
        await _speech.invokeMethod<void>('speak', {
          'text':
              'I heard $words. Please say yes to modify display and actions, or no to continue.',
          'automatic': true,
        });
      }
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Voice input is unavailable. Use Yes or No.'),
          ),
        );
      }
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Voice input is unavailable. Use Yes or No.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer,
                      child: Icon(
                        Icons.tune_rounded,
                        size: 28,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      header: true,
                      child: Text(
                        'Modify display and actions?',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Choose Yes to adjust text size, contrast, motion, touch exploration, and voice support. Choose No to continue with your saved settings.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () => _read(),
                          icon: const Icon(Icons.volume_up_outlined),
                          label: const Text('Read question'),
                        ),
                        TextButton.icon(
                          onPressed: _listening ? null : _answerWithVoice,
                          icon: _listening
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.mic_none_outlined),
                          label: Text(
                            _listening ? 'Listening…' : 'Answer with voice',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: widget.onModify,
                      icon: const Icon(Icons.tune_rounded),
                      label: const Text('Yes, modify display and actions'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: widget.onContinue,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: const Text('No, continue to EnableWork+'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _StartSupportScreenState extends State<StartSupportScreen>
    with AutomaticVoice<StartSupportScreen> {
  bool saving = false;
  bool listening = false;
  String? feedback;
  static const commands = {
    'larger text': StartSupport.reading,
    'bigger text': StartSupport.reading,
    'large text': StartSupport.reading,
    'larger buttons': StartSupport.touch,
    'reduce animations': StartSupport.calm,
    'voice guidance': StartSupport.accountVoice,
    'voice guide': StartSupport.accountVoice,
    'touch exploration': StartSupport.explore,
  };
  Future<void> finish() async {
    if (saving) return;
    setState(() => saving = true);
    await widget.finish();
    if (mounted) setState(() => saving = false);
  }

  Future<void> command() async {
    cancelAutomaticVoice();
    if (saving || listening) return;
    setState(() => listening = true);
    String? message;
    try {
      final words = await listenWithAssistant(context, {
        'screenDelayElapsed': true,
        'prompt': 'Say a support name or continue.',
      });
      if (!mounted || words == null) return;
      final normalized = words
          .toLowerCase()
          .replaceAll(RegExp(r'[,!.?]'), '')
          .replaceAll(RegExp(r'\bplease\b'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (const {
        'continue',
        'continue to home',
        'go to home',
        'tuloy',
      }.contains(normalized)) {
        await finish();
        return;
      }
      final off = RegExp(r'^(turn off|switch off|disable) | off$')
          .hasMatch(normalized);
      final name = normalized
          .replaceFirst(
            RegExp(r'^((turn|switch) (on|off)|enable|disable) '),
            '',
          )
          .replaceFirst(RegExp(r'^turn |^switch '), '')
          .replaceFirst(RegExp(r' (on|off)$'), '');
      final support = commands[name];
      if (support != null) {
        final next = {...widget.choices};
        if (off) {
          next.remove(support);
        } else {
          next.add(support);
        }
        if (support == StartSupport.explore) {
          if (off) {
            next.add(StartSupport.directTouch);
          } else {
            next.remove(StartSupport.directTouch);
          }
        }
        widget.change(next);
        message = '$name is ${off ? "off" : "on"}.';
      } else {
        message = 'Try larger text, touch exploration, or continue.';
      }
    } on PlatformException {
      message = 'Voice input unavailable. Try again or use the switches.';
    } on MissingPluginException {
      message = 'Use the switches to choose your supports.';
    } finally {
      if (mounted)
        setState(() {
          listening = false;
          feedback = message;
        });
    }
    if (mounted && message != null) {
      await speakVoice(context, message);
      if (mounted &&
          !message.startsWith("Voice input unavailable") &&
          !message.startsWith("Use the switches"))
        scheduleVoice(command);
    }
  }

  static const speech = MethodChannel('enablework_plus/tts');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          ModalRoute.of(context)?.isCurrent == true) {
        scheduleVoice(command);
        unawaited(_read(automatic: true));
      }
    });
  }

  Future<void> _read({bool automatic = false}) async {
    try {
      await speech.invokeMethod<void>('speak', {
        'text': 'How would you like to use this app? After the prompt, say larger text, larger buttons, reduce animations, voice guidance, or touch exploration. Say continue to finish.',
        'automatic': automatic,
      });
    } on PlatformException {
      if (mounted && !automatic) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Read aloud is unavailable.')),
        );
      }
    } on MissingPluginException {
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const WelcomeGuide(),
          const SizedBox(height: 12),
          const FslSectionGuide(GuideSection.welcome),
          const SizedBox(height: 12),
          Text(
            'How would you like to use this app? Choose any supports for this device. You can change them later.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            TextButton.icon(
              onPressed: _read,
              icon: const Icon(Icons.volume_up),
              label: const Text('Read these options aloud'),
            ),
          const SizedBox(height: 8),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            OutlinedButton.icon(
              onPressed: listening || saving ? null : command,
              icon: const Icon(Icons.mic),
              label: const Text('Voice command'),
            ),
          if (feedback != null) Text(feedback!),
          TextButton.icon(
            icon: const Icon(Icons.sign_language_outlined),
            label: const Text('Filipino Sign Language resources'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TouchSection.settings.region(
                  Scaffold(
                    appBar: AppBar(title: const Text('Filipino Sign Language')),
                    body: const SafeArea(child: SignLanguageSupportScreen()),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DeviceSupportChoices(
            choices: widget.choices,
            touchExploration: widget.touchExploration,
            change: saving ? null : widget.change,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: saving ? null : finish,
            child: const Text('Continue'),
          ),
        ],
      ),
    ),
  );
}

class DeviceSupportChoices extends StatelessWidget {
  const DeviceSupportChoices({
    required this.choices,
    required this.touchExploration,
    required this.change,
    super.key,
  });

  final Set<StartSupport> choices;
  final bool touchExploration;
  final ValueChanged<Set<StartSupport>>? change;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    children: [
      for (final support in StartSupport.values.where(
        (s) =>
            s != StartSupport.directTouch &&
            (s != StartSupport.accountVoice && s != StartSupport.explore ||
                (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)),
      ))
        Material(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            title: Text(support.label),
            subtitle: support == StartSupport.explore
                ? const Text(
                    'Slide to hear an item and feel the vibration for its section. Double-tap for a stronger pulse and to open it. Turn off for single taps.',
                  )
                : null,
            value: support == StartSupport.explore
                ? touchExploration
                : choices.contains(support),
            onChanged: change == null
                ? null
                : (on) {
                    final choices = {...this.choices};
                    if (support == StartSupport.explore) {
                      if (on) {
                        choices.remove(StartSupport.directTouch);
                      } else {
                        choices.add(StartSupport.directTouch);
                      }
                    }
                    if (on) {
                      choices.add(support);
                    } else {
                      choices.remove(support);
                    }
                    change!(choices);
                  },
          ),
        ),
    ],
  );
}
