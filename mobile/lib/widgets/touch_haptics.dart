import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Delays from the first pulse. The rhythm still identifies the section on
/// phones whose motors render all touch feedback at the same intensity.
enum TouchSection {
  home([]),
  jobs([75]),
  applications([75, 150]),
  profile([165]),
  settings([75, 225]),
  notifications([150, 225]),
  assistant([150, 300]);

  const TouchSection(this.echoesMs);
  final List<int> echoesMs;

  Widget region(Widget child) => TouchRegion(this, child);
}

/// Leaves labels and actions untouched. Flutter also carries this theme into
/// dialogs and menus opened from the section.
class TouchRegion extends InheritedTheme {
  TouchRegion(this.section, Widget content, {super.key})
    : super(
        child: MetaData(
          metaData: section,
          behavior: HitTestBehavior.translucent,
          child: content,
        ),
      );

  final TouchSection section;

  @override
  Widget wrap(BuildContext context, Widget child) => section.region(child);

  @override
  bool updateShouldNotify(TouchRegion oldWidget) =>
      section != oldWidget.section;
}

class TouchHaptics {
  final _pending = <Timer>[];

  void cancel() {
    for (final timer in _pending) {
      timer.cancel();
    }
    _pending.clear();
  }

  void play(TouchSection section, {bool activate = false}) {
    cancel();
    unawaited(_pulse(activate));
    for (final delay in section.echoesMs) {
      _pending.add(
        Timer(Duration(milliseconds: delay), () => unawaited(_pulse(false))),
      );
    }
  }

  Future<void> _pulse(bool activate) async {
    try {
      // Platform touch feedback respects the user's Android haptic settings.
      if (activate) {
        await HapticFeedback.heavyImpact();
      } else {
        await HapticFeedback.selectionClick();
      }
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
