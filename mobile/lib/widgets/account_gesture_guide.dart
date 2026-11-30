import 'touch_haptics.dart';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import 'voice_guidance.dart';
import 'app_touch_guide.dart';

typedef _Item = ({Element element, String label, VoidCallback activate});

/// The account form owns its controls and callbacks. Re-read the mounted
/// controls for each gesture so a changed form cannot activate a stale action.
class AccountGestureGuide extends StatefulWidget {
  const AccountGestureGuide({
    super.key,
    required this.enabled,
    this.scroll,
    required this.page,
    this.readContent = false,
    required this.child,
  });

  final bool enabled;
  final bool readContent;
  final ScrollController? scroll;
  final String page;
  final Widget child;

  @override
  State<AccountGestureGuide> createState() => _AccountGestureGuideState();
}

class _AccountGestureGuideState extends State<AccountGestureGuide> {
  final _content = GlobalKey();
  Element? _selected;
  String? _label;
  Offset _start = Offset.zero;
  Offset _last = Offset.zero;
  bool _scrolling = false;
  (Element?, String?) _swipeStart = (null, null);
  DateTime? _lastTapAt;
  (Element?, String?) _tapFocus = (null, null);

  @override
  void didUpdateWidget(AccountGestureGuide old) {
    super.didUpdateWidget(old);
    if (widget.page != old.page || widget.enabled != old.enabled) {
      _selected = null;
      _label = null;
    }
  }

  String _buttonLabel(Element button) {
    String label = '';
    void visit(Element child) {
      final w = child.widget;
      if (w is Text) label = w.semanticsLabel ?? w.data ?? label;
      if (label.isEmpty) child.visitChildren(visit);
    }

    button.visitChildren(visit);
    return label;
  }

  List<_Item> _items() {
    final items = <_Item>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Offstage && w.offstage || w is ExcludeSemantics && w.excluding) {
        return;
      }
      if (w is NavigationDestination) {
        final bar = e.findAncestorWidgetOfExactType<NavigationBar>();
        final region = e.findAncestorWidgetOfExactType<TouchRegion>();
        final index =
            bar?.destinations.indexWhere((d) => d == w || d == region) ?? -1;
        if (bar != null && index >= 0 && bar.onDestinationSelected != null) {
          final selected = index == bar.selectedIndex ? ', selected' : '';
          items.add((
            element: e,
            label:
                '${w.label}, tab ${index + 1} of ${bar.destinations.length}$selected',
            activate: () => bar.onDestinationSelected!(index),
          ));
        }
        return;
      }
      if (w is TextField && w.enabled != false && w.focusNode != null) {
        items.add((
          element: e,
          label: '${w.decoration?.labelText ?? "Text"}, edit field',
          activate: () {
            w.focusNode!.requestFocus();
            // Reopening the keyboard matters when the field already has focus.
            void open(Element child) {
              if (child is StatefulElement &&
                  child.state is EditableTextState) {
                (child.state as EditableTextState).requestKeyboard();
              } else {
                child.visitChildren(open);
              }
            }

            e.visitChildren(open);
          },
        ));
      }
      final VoidCallback? action = switch (w) {
        ChoiceChip chip when chip.onSelected != null => () => chip.onSelected!(
          !chip.selected,
        ),
        ButtonStyleButton b => b.onPressed,
        FloatingActionButton b => b.onPressed,
        IconButton b => b.onPressed,
        _ => null,
      };
      if (action != null) {
        final label = (w is IconButton ? w.tooltip : null) ?? _buttonLabel(e);
        if (label.isNotEmpty) {
          items.add((element: e, label: '$label, button', activate: action));
        }
        return;
      }
      if (widget.readContent && w is Text) {
        final text =
            w.semanticsLabel ?? w.data ?? w.textSpan?.toPlainText() ?? '';
        if (text.trim().isNotEmpty) {
          items.add((
            element: e,
            label: text,
            activate: () => speakVoice(context, text),
          ));
        }
        return;
      }
      if (w is ButtonStyleButton ||
          w is IconButton ||
          w is FloatingActionButton) {
        return;
      }
      e.visitChildren(visit);
    }

    (_content.currentContext as Element?)?.visitChildren(visit);
    return items;
  }

  // While the finger is down the content must stay in place.
  bool _explore(Offset point) {
    for (final item in _items().reversed) {
      final box = item.element.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          (Offset.zero & box.size).contains(box.globalToLocal(point))) {
        if (_selected != item.element || _label != item.label) {
          _select(item, reveal: false);
        }
        return true;
      }
    }
    return false;
  }

  void _select(_Item item, {bool reveal = true}) {
    setState(() {
      _selected = item.element;
      _label = item.label;
    });
    if (reveal) {
      Scrollable.ensureVisible(item.element, alignment: 0.45);
    }
    final hint = switch (item.label) {
      'Register as a job seeker, button' =>
        ' Opens the account registration form.',
      'Check job fit, button' => ' Compares your saved profile with this job.',
      'Sign in, button' => ' Signs in with the email and password you entered.',
      'Create job seeker account, button' => ' Submits your registration.',
      'Forgot password, button' => ' Requests a recovery email.',
      'Update password, button' => ' Saves your new password.',
      'Show password, button' => ' Makes the password visible on screen.',
      'FSL guide, button' => ' Opens Filipino Sign Language instructions.',
      _ => '',
    };
    speakVoice(
      context,
      widget.readContent && item.element.widget is Text
          ? item.label
          : '${item.label}.$hint Double tap to activate.',
      automatic: true,
    );
  }

  void _move(int direction, {(Element?, String?)? from}) {
    final items = _items();
    if (items.isEmpty) {
      return;
    }
    final selected = from ?? (_selected, _label);
    final index = items.indexWhere(
      (i) => i.element == selected.$1 && i.label == selected.$2,
    );
    final next = index < 0
        ? (direction > 0 ? 0 : items.length - 1)
        : (index + direction).clamp(0, items.length - 1);
    _select(items[next]);
  }

  void _activate((Element?, String?) selected) {
    for (final item in _items()) {
      if (item.element == selected.$1 && item.label == selected.$2) {
        item.activate();
        return;
      }
    }
    _move(1);
  }

  void _tapOrExplore(Offset point) {
    final now = DateTime.now();
    final isDoubleTap =
        _lastTapAt != null &&
        now.difference(_lastTapAt!) <= const Duration(milliseconds: 350) &&
        _tapFocus.$1 != null;
    if (isDoubleTap) {
      final target = _tapFocus;
      _lastTapAt = null;
      _tapFocus = (null, null);
      _activate(target);
      return;
    }
    _tapFocus = (_selected, _label);
    _lastTapAt = now;
    _explore(point);
  }

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<AppTouchGuide>() != null) {
      return widget.child;
    }
    final active =
        widget.enabled && !MediaQuery.accessibleNavigationOf(context);
    final bar = widget.child;
    return Stack(
      fit: widget.scroll == null ? StackFit.passthrough : StackFit.expand,
      children: [
        KeyedSubtree(key: _content, child: widget.child),
        if (active) ...[
          if (bar is NavigationBar && _selected?.mounted == true)
            Positioned.fill(
              child: IgnorePointer(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final destination in bar.destinations)
                      Expanded(
                        child:
                            destination == _selected!.widget ||
                                destination ==
                                    _selected!
                                        .findAncestorWidgetOfExactType<
                                          TouchRegion
                                        >()
                            ? Container(
                                key: const ValueKey('explored tab indicator'),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            )
          else if (_label != null && bar is! NavigationBar)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Material(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        _label!,
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            key: const ValueKey('exploration surface'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (details) => _tapOrExplore(details.globalPosition),
              onScaleStart: (d) {
                _start = _last = d.focalPoint;
                _scrolling = d.pointerCount >= 2;
                if (!_scrolling) {
                  _explore(d.focalPoint);
                  _swipeStart = (_selected, _label);
                }
              },
              onScaleUpdate: (d) {
                if (d.pointerCount >= 2) {
                  _scrolling = true;
                  if (widget.scroll?.hasClients == true) {
                    final p = widget.scroll!.position;
                    p.jumpTo(
                      (p.pixels - d.focalPointDelta.dy).clamp(
                        p.minScrollExtent,
                        p.maxScrollExtent,
                      ),
                    );
                  }
                }
                if (!_scrolling && d.pointerCount == 1) {
                  _explore(d.focalPoint);
                }
                _last = d.focalPoint;
              },
              onScaleEnd: (_) {
                final delta = _last - _start;
                if (!_scrolling &&
                    delta.dx.abs() >= 30 &&
                    delta.dx.abs() > delta.dy.abs()) {
                  _move(delta.dx > 0 ? 1 : -1, from: _swipeStart);
                }
                _swipeStart = (null, null);
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Mount the whole review so the next gesture can reach items below the fold.
class JobGuideList extends StatefulWidget {
  const JobGuideList({
    required this.enabled,
    required this.page,
    required this.padding,
    required this.children,
    super.key,
  });
  final bool enabled;
  final String page;
  final EdgeInsets padding;
  final List<Widget> children;
  @override
  State<JobGuideList> createState() => _JobGuideListState();
}

class _JobGuideListState extends State<JobGuideList> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<AppTouchGuide>() != null ||
        !androidVoice ||
        !widget.enabled ||
        MediaQuery.accessibleNavigationOf(context)) {
      return ListView(padding: widget.padding, children: widget.children);
    }
    return AccountGestureGuide(
      enabled: true,
      readContent: true,
      page: widget.page,
      scroll: _scroll,
      child: SingleChildScrollView(
        controller: _scroll,
        padding: widget.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.children,
        ),
      ),
    );
  }
}
