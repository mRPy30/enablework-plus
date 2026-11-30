import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'voice_guidance.dart';

class DataRefresh extends StatefulWidget {
  const DataRefresh({
    super.key,
    required this.label,
    required this.reload,
    required this.child,
    this.showRefreshButton = true,
  });
  final bool showRefreshButton;
  final String label;
  final Future<String> Function() reload;
  final Widget child;
  @override
  State<DataRefresh> createState() => _DataRefreshState();
}

class _DataRefreshState extends State<DataRefresh> {
  Future<void>? pending;
  Future<void> refresh() =>
      pending ??= run().whenComplete(() => pending = null);
  Future<void> run() async {
    final voice = VoiceScope.of(context);
    try {
      await HapticFeedback.lightImpact();
    } on MissingPluginException {
      /* Device has no haptic service. */
    } on PlatformException {
      /* Feedback is optional. */
    }
    if (!mounted) return;
    if (voice)
      await speakVoice(
        context,
        'Refreshing ${widget.label.toLowerCase()}.',
        automatic: true,
      );
    if (!mounted) return;
    String result;
    try {
      result = await widget.reload();
    } catch (_) {
      result = 'Unable to refresh. Please try again.';
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true || !visible)
      return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(result)));
    if (voice && VoiceScope.of(context))
      await speakVoice(context, result, automatic: true);
  }

  bool get visible {
    var child = context.findRenderObject();
    while (child != null) {
      final parent = child.parent;
      if (parent is RenderIndexedStack &&
          (parent.index == null ||
              parent.getChildrenAsList()[parent.index!] != child))
        return false;
      if (parent is RenderOffstage && parent.offstage) return false;
      child = parent;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final list = RefreshIndicator(
      onRefresh: refresh,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          physics: AlwaysScrollableScrollPhysics(
            parent: ScrollConfiguration.of(context).getScrollPhysics(context),
          ),
        ),
        child: widget.child,
      ),
    );
    if (!widget.showRefreshButton) {
      return Semantics(
        container: true,
        explicitChildNodes: true,
        customSemanticsActions: {
          CustomSemanticsAction(label: 'Refresh ${widget.label.toLowerCase()}'):
              refresh,
        },
        child: list,
      );
    }
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
            label: Text('Refresh ${widget.label.toLowerCase()}'),
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}
