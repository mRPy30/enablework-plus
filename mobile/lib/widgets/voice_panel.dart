import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _voice = MethodChannel('enablework_plus/voice_search');
int _sequence = 0;
bool _open = false;
int? _handlerOwner;

/// The recognition service returns text; the caller still decides what it means.
Future<String?> listenWithAssistant(
  BuildContext context, [
  Map<String, dynamic> options = const {},
]) async {
  if (_open) return null;
  _open = true;
  final id = ++_sequence;
  try {
    return await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      builder: (_) => _VoicePanel(id: id, options: options),
    );
  } finally {
    _open = false;
  }
}

class _VoicePanel extends StatefulWidget {
  const _VoicePanel({required this.id, required this.options});
  final int id;
  final Map<String, dynamic> options;
  @override
  State<_VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<_VoicePanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 920),
  );
  late final AppLifecycleListener lifecycle;
  String phase = 'starting', words = '', problem = '';
  Timer? retry;
  bool triedAgain = false, pending = false, closing = false;
  bool get active => phase == 'listening' || phase == 'speech';
  bool get current =>
      mounted && !closing && ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onPause: () => close());
    _handlerOwner = widget.id;
    _voice.setMethodCallHandler((call) async {
      if (!current ||
          call.method != 'state' ||
          call.arguments['id'] != widget.id) {
        return;
      }
      setState(() {
        phase = call.arguments['phase'] as String;
        words = call.arguments['text'] as String? ?? words;
      });
      updatePulse();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (current) start();
    });
  }

  void updatePulse() {
    if (active && !MediaQuery.disableAnimationsOf(context)) {
      if (!pulse.isAnimating) pulse.repeat(reverse: true);
    } else {
      pulse.stop();
      pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    updatePulse();
    final route = ModalRoute.of(context);
    if (route != null && route.isActive && !route.isCurrent && !closing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || closing || !route.isActive || route.isCurrent) return;
        closing = true;
        retry?.cancel();
        if (pending) unawaited(cancelNative());
        route.navigator?.removeRoute(route);
      });
    }
  }

  void close([String? text]) {
    if (!current) return;
    closing = true;
    retry?.cancel();
    if (pending) unawaited(cancelNative());
    Navigator.of(context).pop(text);
  }

  Future<void> cancelNative() async {
    try {
      await _voice.invokeMethod<void>('cancel', {'id': widget.id});
    } on PlatformException {
      // Android may have already released the recognizer on pause.
    } on MissingPluginException {
      // A device without recognition has no microphone session to cancel.
    }
  }

  Future<void> start() async {
    if (pending || !current) return;
    retry?.cancel();
    setState(() {
      pending = true;
      phase = 'starting';
      words = '';
    });
    try {
      final text = await _voice.invokeMethod<String>('listen', {
        ...widget.options,
        'id': widget.id,
        if (triedAgain) 'screenDelayElapsed': true,
      });
      pending = false;
      if (current) close(text);
    } on PlatformException catch (error) {
      pending = false;
      if (!current) return;
      setState(() {
        phase = error.code == 'NO_SPEECH' ? 'silent' : 'error';
        problem =
            error.message ??
            'Voice input is unavailable. You can continue using touch.';
      });
      updatePulse();
      if (phase == 'silent' && !triedAgain) {
        triedAgain = true;
        retry = Timer(const Duration(seconds: 5), start);
      }
    } on MissingPluginException {
      pending = false;
      if (current) {
        setState(() {
          phase = 'error';
          problem = 'Voice recognition is unavailable on this device.';
        });
      }
    }
  }

  @override
  void dispose() {
    retry?.cancel();
    if (pending && !closing) unawaited(cancelNative());
    if (_handlerOwner == widget.id) {
      _handlerOwner = null;
      _voice.setMethodCallHandler(null);
    }
    lifecycle.dispose();
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = switch (phase) {
      'permission' => 'Microphone permission',
      'waiting' => 'Getting ready',
      'listening' => 'Speak now',
      'speech' => 'Hearing you',
      'processing' => 'Processing speech',
      'silent' => 'No speech detected',
      'error' => 'Voice input unavailable',
      _ => 'Starting microphone',
    };
    final hint = switch (phase) {
      'error' || 'silent' => problem,
      'permission' => 'Allow microphone access to use voice input.',
      'waiting' => 'Listening starts in five seconds.',
      'processing' => 'Finishing your transcript…',
      _ =>
        widget.options['prompt'] as String? ??
            'Say a job title, company or city.',
    };
    return PopScope<String>(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop || closing) return;
        closing = true;
        retry?.cancel();
        if (pending) unawaited(cancelNative());
      },
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .65,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(
                      child: AnimatedBuilder(
                        animation: pulse,
                        builder: (_, _) => Container(
                          width: 58,
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                colors.primary,
                                Color.lerp(
                                  colors.primary,
                                  colors.secondary,
                                  .45,
                                )!,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: colors.primary.withValues(alpha: .14),
                                blurRadius: 6 + 8 * pulse.value,
                                spreadRadius: 2 + 3 * pulse.value,
                              ),
                            ],
                          ),
                          child: Icon(
                            active ? Icons.mic : Icons.mic_none,
                            color: colors.onPrimary,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'EnableWork+ Voice',
                            style: theme.textTheme.labelLarge,
                          ),
                          Semantics(
                            liveRegion: true,
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.headlineSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (active)
                  ExcludeSemantics(
                    child: SizedBox(
                      height: 44,
                      child: AnimatedBuilder(
                        animation: pulse,
                        builder: (_, _) => Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(23, (i) {
                            final envelope = math.sin(math.pi * (i + 1) / 24);
                            final wave = math.sin(
                              i * .88 + pulse.value * math.pi,
                            );
                            return Flexible(
                              child: Container(
                                width: 5,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                height: 5 + 32 * envelope * wave.abs(),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: i == 11
                                      ? colors.secondary
                                      : colors.primary,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                Text(hint, style: theme.textTheme.bodyLarge),
                if (words.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          words,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(72, 48),
                      ),
                      onPressed: () => close(),
                      child: const Text('Cancel'),
                    ),
                    if (phase == 'silent' || phase == 'error')
                      FilledButton(
                        onPressed: start,
                        child: const Text('Try again'),
                      ),
                    if (active)
                      FilledButton(
                        onPressed: () => _voice.invokeMethod<void>('finish', {
                          'id': widget.id,
                        }),
                        child: const Text('Finish speaking'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
