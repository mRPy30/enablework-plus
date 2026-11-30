import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'voice_guidance.dart';
import 'touch_haptics.dart';

typedef _Target = ({
  SemanticsNode node,
  Rect bounds,
  String label,
  bool actionable,
});

/// One touch surface above the Navigator includes pages, dialogs and sheets.
class AppTouchGuide extends StatefulWidget {
  const AppTouchGuide({super.key, required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  State<AppTouchGuide> createState() => _AppTouchGuideState();
}

class _AppTouchGuideState extends State<AppTouchGuide>
    with WidgetsBindingObserver {
  final _content = GlobalKey();
  final _haptics = TouchHaptics();
  SemanticsHandle? _handle;
  _Target? _focus;
  int? _swipeAnchor;
  final Map<int, Offset> _touchPoints = {};
  bool _scrolling = false;
  Offset _start = Offset.zero;
  Offset _last = Offset.zero;

  void _sync() {
    if (widget.enabled) {
      _handle ??= SemanticsBinding.instance.ensureSemantics();
    } else {
      _haptics.cancel();
      _touchPoints.clear();
      _scrolling = false;
      _handle?.dispose();
      _handle = null;
      _focus = null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _haptics.cancel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AppTouchGuide old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _haptics.cancel();
    _handle?.dispose();
    super.dispose();
  }

  List<_Target> _targets({Offset? at}) {
    final root = View.pipelineOwnerOf(context)
        .semanticsOwner
        ?.rootSemanticsNode;
    final box = _content.currentContext?.findRenderObject() as RenderBox?;
    if (root == null || box == null) return [];
    final ratio = View.of(context).devicePixelRatio;
    final viewport = Offset.zero & box.size;
    final targets = <_Target>[];
    bool visit(SemanticsNode node, Matrix4 parent, Rect clip) {
      if (node.isInvisible ||
          node.isMergedIntoParent ||
          node.flagsCollection.isHidden) {
        return false;
      }
      final transform = parent.clone();
      if (node.transform != null) transform.multiply(node.transform!);
      final bounds = MatrixUtils.transformRect(
        transform,
        node.rect,
      ).intersect(clip).intersect(viewport);
      if (bounds.isEmpty || (at != null && !bounds.contains(at))) {
        return false;
      }
      var hasNamedChild = false;
      node.visitChildren((child) {
        hasNamedChild = visit(child, transform, bounds) || hasNamedChild;
        return true;
      });
      final data = node.getSemanticsData();
      final flags = data.flagsCollection;
      final name = (data.label.isEmpty ? data.tooltip : data.label).trim();
      var added = false;
      if (name.isNotEmpty && !flags.scopesRoute) {
        final canTap =
            data.hasAction(SemanticsAction.tap) &&
            flags.isEnabled != Tristate.isFalse;
        final label = [
          name,
          if (flags.isTextField) 'edit field' else if (flags.isButton) 'button',
          if (flags.isToggled != Tristate.none)
            flags.isToggled == Tristate.isTrue ? 'on' : 'off',
          if (flags.isSelected == Tristate.isTrue) 'selected',
          if (flags.isEnabled == Tristate.isFalse) 'disabled',
        ].join(', ');
        // Parent semantics frequently repeat every child label. Keep controls,
        // then only keep text that does not have another named semantic child.
        // This makes swipe traversal predictable and skips off-screen list items.
        if (canTap || !hasNamedChild) {
          targets.add((
            node: node,
            bounds: bounds,
            label: label,
            actionable: canTap,
          ));
          added = true;
        }
      }
      return added || hasNamedChild;
    }

    visit(
      root,
      Matrix4.diagonal3Values(1 / ratio, 1 / ratio, 1),
      Offset.zero & box.size,
    );
    targets.sort((a, b) {
      final vertical = a.bounds.top.compareTo(b.bounds.top);
      return vertical != 0 ? vertical : a.bounds.left.compareTo(b.bounds.left);
    });
    return targets;
  }

  TouchSection _sectionAt(Offset center) {
    final box = _content.currentContext!.findRenderObject() as RenderBox;
    final path = BoxHitTestResult();
    box.hitTest(path, position: center);
    for (final entry in path.path) {
      if (entry.target case RenderMetaData(
        metaData: final TouchSection section,
      )) {
        return section;
      }
    }
    return TouchSection.home;
  }

  void _select(_Target target, {bool newTouch = false}) {
    final sameItem =
        _focus?.label == target.label && _focus?.node.id == target.node.id;
    if (newTouch || !sameItem) {
      _haptics.play(_sectionAt(target.bounds.center));
    }
    if (sameItem) return;
    setState(() => _focus = target);
    speakVoice(
      context,
      target.actionable
          ? '${target.label}. Double tap to activate.'
          : target.label,
      automatic: true,
    );
  }

  bool _explore(Offset position, {bool newTouch = false}) {
    final hits = _targets(at: position);
    if (hits.isEmpty) return false;
    _select(
      hits.reversed.where((t) => t.actionable).firstOrNull ?? hits.last,
      newTouch: newTouch,
    );
    return true;
  }

  void _activate() {
    final selected = _focus;
    if (selected == null) return;
    final current = _targets(at: selected.bounds.center)
        .where((target) => target.label == selected.label)
        .firstOrNull;
    setState(() => _focus = null);
    if (current != null && current.actionable && current.node.owner != null) {
      _haptics.play(_sectionAt(current.bounds.center), activate: true);
      current.node.owner!.performAction(current.node.id, SemanticsAction.tap);
    }
  }

  void _scroll(Offset position, Offset delta) {
    final box = _content.currentContext!.findRenderObject() as RenderBox;
    final path = BoxHitTestResult();
    box.hitTest(path, position: box.globalToLocal(position));
    // Dispatch a scroll signal to the actual scrollable under both fingers.
    path.add(HitTestEntry(GestureBinding.instance));
    GestureBinding.instance.dispatchEvent(
      PointerScrollEvent(position: position, scrollDelta: -delta),
      path,
    );
  }

  Offset _localPoint(Offset globalPoint) {
    final box = _content.currentContext!.findRenderObject() as RenderBox;
    return box.globalToLocal(globalPoint);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _content, child: widget.child),
      if (_handle != null) ...[
        if (_focus case final target?)
          Positioned.fromRect(
            rect: target.bounds,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('touch hover'),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        for (final entry in _touchPoints.entries)
          Positioned(
            left: _localPoint(entry.value).dx - 24,
            top: _localPoint(entry.value).dy - 24,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Container(
                  key: ValueKey('touch ring ${entry.key}'),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.12),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          key: const ValueKey('app touch surface'),
          child: Listener(
            onPointerDown: (event) {
              setState(() => _touchPoints[event.pointer] = event.position);
              if (_touchPoints.length == 1) {
                _scrolling = false;
                final previous = _focus?.node.id;
                _explore(event.position, newTouch: true);
                _swipeAnchor = previous ?? _focus?.node.id;
              } else {
                _scrolling = true;
                _haptics.cancel();
              }
            },
            onPointerMove: (event) {
              setState(() => _touchPoints[event.pointer] = event.position);
              if (!_scrolling && _touchPoints.length == 1) {
                _explore(event.position);
              }
            },
            onPointerUp: (event) =>
                setState(() => _touchPoints.remove(event.pointer)),
            onPointerCancel: (event) =>
                setState(() => _touchPoints.remove(event.pointer)),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (details) => _explore(details.globalPosition),
              onDoubleTap: _activate,
              dragStartBehavior: DragStartBehavior.down,
              onScaleStart: (d) {
                _start = _last = d.focalPoint;
                if (d.pointerCount > 1) _scrolling = true;
                // Do not explore here. A one-finger horizontal drag begins over a
                // valid item most of the time, and selecting it at the start would
                // incorrectly swallow the requested left or right navigation.
              },
              onScaleUpdate: (d) {
                _last = d.focalPoint;
                if (d.pointerCount > 1) {
                  _scrolling = true;
                  if (_focus != null) setState(() => _focus = null);
                  _scroll(_last, d.focalPointDelta);
                }
              },
              onScaleEnd: (_) {
                final delta = _last - _start;
                if (_scrolling ||
                    delta.dx.abs() < 30 ||
                    delta.dx.abs() < delta.dy.abs()) {
                  return;
                }
                final items = _targets();
                if (items.isEmpty) return;
                final index = items.indexWhere(
                  (target) => target.node.id == _swipeAnchor,
                );
                final next = index < 0
                    ? (delta.dx > 0 ? 0 : items.length - 1)
                    : (index + (delta.dx > 0 ? 1 : -1)).clamp(
                        0,
                        items.length - 1,
                      );
                _select(items[next]);
              },
            ),
          ),
        ),
      ],
    ],
  );
}
