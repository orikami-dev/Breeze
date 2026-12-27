/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

/// Breeze 3.4 (Orikami, 2026-12-27: elements of Cirrus in Breeze): the strip
/// of Bibliothèque and Explorer on a TV: one line of pills at the top, the
/// content of the one chosen right under it, instead of a page of tiles that
/// open other pages.
library;

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/theme/ongaku_motion.dart';
import 'package:musify/ongaku/tv/tv_motion.dart';
import 'package:musify/ongaku/tv/tv_settings.dart' show BreezeTvBack;
import 'package:musify/ongaku/tv/tv_widgets.dart';

/// One pill of a [BreezeTvStripPage] and what it shows: a TV page
/// ([BreezeTvPage]), which finds the strip around it.
class BreezeTvStripEntry {
  const BreezeTvStripEntry({
    required this.id,
    required this.icon,
    required this.label,
    required this.builder,
  });

  final String id;
  final IconData icon;
  final String label;
  final WidgetBuilder builder;
}

/// A page with a strip: Left and Right move along the pills and the content
/// follows once the remote has rested [rest]; OK or Down goes into it at
/// once; Up from its first row, or Back, comes back to the strip; Left on
/// the first pill opens the rail.
class BreezeTvStripPage extends StatefulWidget {
  const BreezeTvStripPage({super.key, required this.entries});

  final List<BreezeTvStripEntry> entries;

  static const rest = Duration(milliseconds: 350);

  @override
  State<BreezeTvStripPage> createState() => _BreezeTvStripPageState();
}

class _BreezeTvStripPageState extends State<BreezeTvStripPage>
    implements BreezeTvStripHost {
  final _nodes = <String, FocusNode>{};

  /// Has focus while a pill has it.
  final _strip = FocusNode(
    debugLabel: 'Breeze TV strip',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Has focus while the content has it.
  final _content = FocusNode(
    debugLabel: 'Breeze TV strip content',
    canRequestFocus: false,
    skipTraversal: true,
  );

  late String _shown = widget.entries.first.id;
  Timer? _timer;

  /// The pill the remote was last on.
  late String _last = _shown;

  /// The remote was last on the strip (where it comes back from the rail).
  bool _onStrip = true;

  @override
  bool get hadRemote => _onStrip;

  @override
  void initState() {
    super.initState();
    _strip.addListener(() {
      if (_strip.hasFocus) _onStrip = true;
    });
    _content.addListener(() {
      if (_content.hasFocus) _onStrip = false;
    });
    BreezeTvBack.add(_onBack);
  }

  @override
  void didUpdateWidget(BreezeTvStripPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A pill may go (offline, hidden on the phone).
    final ids = {for (final entry in widget.entries) entry.id};
    if (!ids.contains(_shown)) _shown = widget.entries.first.id;
    if (ids.contains(_last)) return;
    final hadFocus = _nodes[_last]?.hasFocus ?? false;
    _last = _shown;
    _timer?.cancel();
    if (!hadFocus) return;
    // It had the remote: the one whose content shows takes it.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) focusStrip();
    });
  }

  @override
  void dispose() {
    BreezeTvBack.remove(_onBack);
    _timer?.cancel();
    for (final node in _nodes.values) {
      node.dispose();
    }
    _strip.dispose();
    _content.dispose();
    super.dispose();
  }

  FocusNode _node(String id) =>
      _nodes[id] ??= FocusNode(debugLabel: 'Breeze TV pill $id')
        ..addListener(() {
          if (_nodes[id]?.hasPrimaryFocus ?? false) _focused(id);
        });

  void _focused(String id) {
    _last = id;
    final context = _nodes[id]?.context;
    final box = context?.findRenderObject();
    // Not laid out yet under a page opened over this one.
    if (context != null && box is RenderBox && box.hasSize) {
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: BreezeTvMotion.scroll,
          curve: OngakuMotion.curve,
        ),
      );
    }
    _timer?.cancel();
    if (id == _shown) return;
    _timer = Timer(BreezeTvStripPage.rest, () => _show(id));
  }

  void _show(String id) {
    _timer?.cancel();
    if (id != _shown && mounted) setState(() => _shown = id);
  }

  @override
  void focusStrip() => _node(_last).requestFocus();

  /// Into the content of [id], shown first if it is not yet.
  void _enter(String id) {
    _show(id);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) BreezeTvPage.focusVisible(fromStrip: true);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Back in the content: the strip first, then the shell's own steps.
  bool _onBack() {
    if (!mounted || !_content.hasFocus) return false;
    focusStrip();
    return true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final entries = widget.entries;
    final at = entries.indexWhere(
      (entry) => _nodes[entry.id]?.hasPrimaryFocus ?? false,
    );
    if (at < 0) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        if (at > 0) {
          _node(entries[at - 1].id).requestFocus();
        } else {
          BreezeTvNavigation.toRail(context);
        }
      case LogicalKeyboardKey.arrowRight:
        if (at < entries.length - 1) _node(entries[at + 1].id).requestFocus();
      case LogicalKeyboardKey.arrowDown:
        _enter(entries[at].id);
      case LogicalKeyboardKey.arrowUp:
        break;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// The pills fade out at the sides of the strip instead of being cut: a
  /// gradient drawn over them (no layer, no mask).
  Widget _fade(BuildContext context, {required bool start}) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return Positioned(
      left: start ? 0 : null,
      right: start ? null : 0,
      top: 0,
      bottom: 0,
      width: TvMetrics.pageStart,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: start ? Alignment.centerLeft : Alignment.centerRight,
              end: start ? Alignment.centerRight : Alignment.centerLeft,
              colors: [background, background.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final shown = entries.firstWhere(
      (entry) => entry.id == _shown,
      orElse: () => entries.first,
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
            focusNode: _strip,
            onKeyEvent: _onKey,
            child: Stack(
              children: [
                SingleChildScrollView(
                  key: const ValueKey('breeze-tv-strip'),
                  scrollDirection: Axis.horizontal,
                  // Room for the pill in focus to grow.
                  padding: const EdgeInsets.fromLTRB(
                    TvMetrics.pageStart,
                    6,
                    TvMetrics.pageStart,
                    12,
                  ),
                  child: Row(
                    children: [
                      for (final (index, entry) in entries.indexed) ...[
                        if (index > 0) const SizedBox(width: 10),
                        _Pill(
                          key: ValueKey('breeze-tv-pill-${entry.id}'),
                          focusNode: _node(entry.id),
                          icon: entry.icon,
                          label: entry.label,
                          shown: entry.id == shown.id,
                          autofocus: entry.id == shown.id,
                          onTap: () => _enter(entry.id),
                        ),
                      ],
                    ],
                  ),
                ),
                _fade(context, start: true),
                _fade(context, start: false),
              ],
            ),
          ),
          Expanded(
            child: Focus(
              focusNode: _content,
              child: BreezeTvStripScope(
                host: this,
                // Breeze 3.4.1: it follows the way along the pills.
                child: BreezeTvReveal.along(
                  place: entries.indexOf(shown),
                  along: Axis.horizontal,
                  child: KeyedSubtree(
                    key: ValueKey('breeze-tv-strip-${shown.id}'),
                    child: Builder(builder: shown.builder),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A pill: the theme's colour whole under the remote, a quarter of it for
/// the content shown. Only its scale moves.
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.focusNode,
    required this.icon,
    required this.label,
    required this.shown,
    required this.autofocus,
    required this.onTap,
  });

  final FocusNode focusNode;
  final IconData icon;
  final String label;
  final bool shown;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return BreezeTvPressable(
      focusNode: focusNode,
      autofocus: autofocus,
      onTap: onTap,
      semanticLabel: label,
      builder: (context, focused) {
        final ink = focused ? colorScheme.onPrimary : colorScheme.onSurface;
        return AnimatedScale(
          scale: focused ? 1.05 : 1,
          duration: BreezeTvMotion.focus,
          curve: OngakuMotion.curve,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: focused
                  ? colorScheme.primary
                  : shown
                  ? colorScheme.primary.withValues(alpha: 0.25)
                  : colorScheme.onSurface.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: focused
                    ? Colors.white.withValues(alpha: 0.7)
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: shown && !focused ? colorScheme.primary : ink,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The head of a list under a strip, which already names it: its buttons
/// and, beside them, its [facts] (« 12 titres · 48 min »).
class BreezeTvStripActions extends StatelessWidget {
  const BreezeTvStripActions({super.key, required this.buttons, this.facts});

  /// [BreezeTvButton]s, or widgets that hold one.
  final List<Widget> buttons;
  final String? facts;

  @override
  Widget build(BuildContext context) {
    final facts = this.facts;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TvMetrics.pageStart,
        6,
        TvMetrics.pageEnd,
        10,
      ),
      child: BreezeTvRow.custom(
        itemCount: buttons.length,
        child: Wrap(
          spacing: 14,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (index, button) in buttons.indexed)
              BreezeTvRowItem(index: index, child: button),
            if (facts != null && facts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  facts,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
