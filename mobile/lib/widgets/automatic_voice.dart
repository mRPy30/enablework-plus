import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Starts one listening session while its screen is still visible and quiet.
mixin AutomaticVoice<T extends StatefulWidget> on State<T> {
  Timer? _voiceTimer;
  int _generation = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: cancelAutomaticVoice);
  }

  void cancelAutomaticVoice() {
    _generation++;
    _voiceTimer?.cancel();
  }

  void scheduleVoice(
    Future<void> Function() listen, {
    bool Function()? enabled,
  }) {
    cancelAutomaticVoice();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final generation = _generation;
    bool ready() =>
        mounted &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true &&
        (enabled?.call() ?? true);
    Future<void> start() async {
      if (!ready()) return;
      try {
        final speaking = await const MethodChannel('enablework_plus/tts')
            .invokeMethod<bool>('isSpeaking');
        if (!ready()) return;
        if (speaking == true) {
          _voiceTimer = Timer(const Duration(milliseconds: 300), start);
        } else {
          await listen();
        }
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    }

    _voiceTimer = Timer(const Duration(seconds: 5), start);
  }

  @override
  void dispose() {
    cancelAutomaticVoice();
    _lifecycle.dispose();
    super.dispose();
  }
}
