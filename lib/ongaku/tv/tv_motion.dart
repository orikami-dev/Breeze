/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

/// Breeze 3.1.1: the light interface of a TV, one switch for the whole app.
///
/// A TV's graphics chip is far weaker than a phone's (Orikami's: a Mali-G52
/// at 1080p, about 550 MB of free memory) and it draws the whole screen
/// again for every frame of an animation. So while [BreezeTvMotion.lite]
/// (a TV):
///
/// * every page comes in the same cheap way ([BreezeTvMotion.transition]):
///   the page left disappears at once, the new one is drawn whole from the
///   first frame under a veil of the background colour that clears in
///   [BreezeTvMotion.pageIn]. Never two pages at once: no cross-fade (the
///   « images fantômes »), no parallax, no shadow.
/// * Breeze 3.4.1 (« passer d'un écran à l'autre est très direct »): under
///   that veil the page slides a short way ([BreezeTvReveal]) from the side
///   it was called from, and Back brings the page under it from the other
///   side in [BreezeTvMotion.pageBack]. The veil already had the screen
///   drawn again on each of these frames, the slide adds nothing to draw.
/// * the glass has no blur ([BreezeTvMotion.blur]) and no shadow
///   ([BreezeTvMotion.shadows]): an opaque tinted surface.
/// * `BreezeTvLayer` turns the system's « remove animations » on, which the
///   app's helpers already follow (sheets and dialogs as a short fade,
///   still artwork and backgrounds, the cover's colour at once).
/// * pictures are decoded at the size they are shown
///   (`OngakuCoverImage`, [breezeTvDecodeSize]) and the image cache is kept
///   small ([BreezeTvMotion.applyImageBudget]).
///
/// Phones, foldables, tablets and cars never see any of it.
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageRoute, CupertinoPageTransitionsBuilder;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:go_router/go_router.dart' show CustomTransitionPage;
import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/theme/ongaku_motion.dart';
import 'package:musify/ongaku/tv/tv_mode.dart';

abstract final class BreezeTvMotion {
  /// True on a TV: effects off, cheap transitions.
  static bool get lite => BreezeTv.active.value;

  /// The new page slides in, its veil clearing, in this time.
  static const pageIn = Duration(milliseconds: 260);

  /// Back: the page under it comes back in this time.
  static const pageBack = Duration(milliseconds: 200);

  /// How far a page slides, in logical pixels.
  static const travel = 36.0;

  /// The rail opens and closes in this time.
  static const rail = Duration(milliseconds: 120);

  /// The card or button the remote moves to grows in this time.
  static const focus = Duration(milliseconds: 90);

  /// A row or a page scrolls to the remote in this time.
  static const scroll = Duration(milliseconds: 160);

  /// Glass with its blurred copy of what is behind (false on a TV).
  static bool get blur => !lite;

  /// Soft shadows under glass, cards and buttons (false on a TV).
  static bool get shadows => !lite;

  /// The image cache on a TV: 48 MB and 160 pictures (Flutter's default
  /// is 100 MB and 1000), about two pages of covers at the size shown.
  static const imageCacheBytes = 48 << 20;
  static const imageCacheCount = 160;

  /// Keeps the decoded pictures within the TV's budget.
  static void applyImageBudget() {
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = imageCacheBytes
      ..maximumSize = imageCacheCount;
  }

  /// The transition of every page on a TV (`transitionsBuilder`): it slides
  /// in from the right, as a page of a phone does.
  static Widget transition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _BreezeTvPageIn(
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    from: const Offset(1, 0),
    child: child,
  );

  /// Hides the page under a page coming in (`delegatedTransition`): a
  /// route that would not follow the new page's transition otherwise (a
  /// `MaterialPageRoute` under a `CupertinoPageRoute`) still stops being
  /// drawn from the first frame.
  static Widget? covered(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) => _BreezeTvCovered(
    page: animation,
    secondaryAnimation: secondaryAnimation,
    child: child ?? const SizedBox.shrink(),
  );

  /// A page of the router with the TV's transition.
  static Page<T> page<T>({
    required LocalKey key,
    required Widget child,
    String? name,
    Object? arguments,
  }) => CustomTransitionPage<T>(
    key: key,
    name: name,
    arguments: arguments,
    child: child,
    transitionDuration: pageIn,
    reverseTransitionDuration: Duration.zero,
    transitionsBuilder: transition,
  );
}

/// The app's page route (the iOS slide), with the TV's transition while
/// [BreezeTvMotion.lite]. Use it instead of `CupertinoPageRoute`.
class BreezePageRoute<T> extends CupertinoPageRoute<T> {
  BreezePageRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
    super.maintainState,
  });

  @override
  Duration get transitionDuration =>
      BreezeTvMotion.lite ? BreezeTvMotion.pageIn : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      BreezeTvMotion.lite ? Duration.zero : super.reverseTransitionDuration;

  @override
  Color? get barrierColor => BreezeTvMotion.lite ? null : super.barrierColor;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      BreezeTvMotion.lite ? BreezeTvMotion.covered : super.delegatedTransition;

  /// On a TV, any page coming over this one hides it (the iOS route only
  /// follows iOS routes).
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      BreezeTvMotion.lite
      ? nextRoute is PageRoute && !nextRoute.fullscreenDialog
      : super.canTransitionTo(nextRoute);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => BreezeTvMotion.lite
      ? BreezeTvMotion.transition(context, animation, secondaryAnimation, child)
      : super.buildTransitions(context, animation, secondaryAnimation, child);
}

/// Breeze 3.4.1: a page of a TV that rises from the bottom (the player).
/// The page under it, whatever its kind, stops being drawn and comes back
/// from above.
class BreezeTvRiseRoute<T> extends PageRouteBuilder<T> {
  BreezeTvRiseRoute({required WidgetBuilder builder})
    : super(
        pageBuilder: (context, _, _) => builder(context),
        transitionDuration: BreezeTvMotion.pageIn,
        reverseTransitionDuration: Duration.zero,
      );

  @override
  DelegatedTransitionBuilder? get delegatedTransition => BreezeTvMotion.covered;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _BreezeTvPageIn(
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    from: const Offset(0, 1),
    child: child,
  );
}

/// The theme's page transitions (`MaterialPageRoute`): the iOS slide, or
/// the TV's transition while [BreezeTvMotion.lite].
class BreezePageTransitionsBuilder extends PageTransitionsBuilder {
  const BreezePageTransitionsBuilder();

  static const _phone = CupertinoPageTransitionsBuilder();

  @override
  Duration get transitionDuration =>
      BreezeTvMotion.lite ? BreezeTvMotion.pageIn : _phone.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      BreezeTvMotion.lite ? Duration.zero : _phone.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      BreezeTvMotion.lite ? BreezeTvMotion.covered : _phone.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => BreezeTvMotion.lite
      ? BreezeTvMotion.transition(context, animation, secondaryAnimation, child)
      : _phone.buildTransitions<T>(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );
}

/// The size in pixels to decode a picture shown in a box of [width] x
/// [height] logical pixels so that it still covers the box (BoxFit.cover),
/// or null when the box is unbounded. Only one side is given, the picture
/// keeps its shape: the height for a square or tall box (a 16:9 cover is
/// then wide enough too), the width for a wide one. Rounded up to 64 px so
/// the cards of a page share their decoded copies.
({int? width, int? height})? breezeTvDecodeSize(
  double width,
  double height,
  double devicePixelRatio,
) {
  int bucket(double logical) =>
      math.max(64, ((logical * devicePixelRatio) / 64).ceil() * 64);
  final w = width.isFinite && width > 0 ? width : null;
  final h = height.isFinite && height > 0 ? height : null;
  if (h != null && (w == null || h >= w)) {
    return (width: null, height: bucket(h));
  }
  if (w != null) return (width: bucket(w), height: null);
  return null;
}

/// The TV page transition: see [BreezeTvMotion].
class _BreezeTvPageIn extends StatefulWidget {
  const _BreezeTvPageIn({
    required this.animation,
    required this.secondaryAnimation,
    required this.from,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;

  /// The side the page comes from.
  final Offset from;
  final Widget child;

  @override
  State<_BreezeTvPageIn> createState() => _BreezeTvPageInState();
}

class _BreezeTvPageInState extends State<_BreezeTvPageIn> {
  /// The side the page comes in from, once it is pushed over another one. A
  /// page there from the start (the first of a tab) stays in place.
  Offset? _from;
  Duration _duration = BreezeTvMotion.pageIn;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
    if (widget.animation.status == AnimationStatus.forward) {
      _from = widget.from;
    } else if (_BreezeTvCoveredState.shownAgain(widget.animation)) {
      _from = -_BreezeTvCoveredState.left;
      _duration = BreezeTvMotion.pageBack;
    }
  }

  @override
  void didUpdateWidget(_BreezeTvPageIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.forward) {
      // Flutter's heroes measure a page on a first frame, not shown, where
      // its animation says it is over: it starts after it.
      if (mounted && _from == null) setState(() => _from = widget.from);
    } else if (status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed) {
      // Leaving: the page under it, shown again on the next frame, comes
      // from the other side.
      _BreezeTvCoveredState.left = widget.from;
    }
  }

  @override
  Widget build(BuildContext context) {
    // The same widgets on every frame: the page keeps its state.
    return _BreezeTvCovered(
      secondaryAnimation: widget.secondaryAnimation,
      from: _from,
      duration: _duration,
      child: Padding(padding: BreezeTvBleed.of(context), child: widget.child),
    );
  }
}

/// Breeze 3.4: the shell's pages reach the screen's top and right edges;
/// their content keeps [insets] from them (the TV's safe area), put around
/// every page by its transition. Only a picture made for it goes beyond
/// (the showcase of Accueil). Zero outside the shell (the player).
class BreezeTvBleed extends InheritedWidget {
  const BreezeTvBleed({super.key, required this.insets, required super.child});

  final EdgeInsets insets;

  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BreezeTvBleed>()?.insets ??
      EdgeInsets.zero;

  @override
  bool updateShouldNotify(BreezeTvBleed old) => old.insets != insets;
}

/// A page with another page over it is no longer drawn, from the very
/// first frame (the push starts the animation before that frame; the page
/// coming in is opaque anyway). Back over it: drawn again at once, coming
/// from the side opposite to the page that left.
class _BreezeTvCovered extends StatefulWidget {
  const _BreezeTvCovered({
    this.page,
    required this.secondaryAnimation,
    this.from,
    this.duration = BreezeTvMotion.pageIn,
    required this.child,
  });

  /// Around the page's own transition ([BreezeTvMotion.covered]): the
  /// page's animation. Flutter takes this widget away as soon as the page
  /// is shown again, so the transition inside has to be told.
  final Animation<double>? page;
  final Animation<double> secondaryAnimation;

  /// The side the page comes in from, in [duration]; null: it is just
  /// there.
  final Offset? from;
  final Duration duration;
  final Widget child;

  @override
  State<_BreezeTvCovered> createState() => _BreezeTvCoveredState();
}

class _BreezeTvCoveredState extends State<_BreezeTvCovered> {
  /// The side the last page that left had come from.
  static Offset left = const Offset(1, 0);

  static final _again = Expando<bool>();

  /// Whether the page of [animation] has just been shown again (once).
  static bool shownAgain(Animation<double> animation) {
    final again = _again[animation] ?? false;
    _again[animation] = null;
    return again;
  }

  bool _covered = false;

  /// How many times the page came in or was shown again; the last time,
  /// it was shown again.
  int _shown = 0;
  bool _back = false;

  @override
  void initState() {
    super.initState();
    _listen(widget.secondaryAnimation);
    _covered = _isCovered;
  }

  void _listen(Animation<double> animation) => animation
    ..addListener(_update)
    ..addStatusListener(_onStatus);

  void _forget(Animation<double> animation) => animation
    ..removeListener(_update)
    ..removeStatusListener(_onStatus);

  @override
  void didUpdateWidget(_BreezeTvCovered oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.from != null && oldWidget.from == null) {
      _shown++;
      _back = false;
    }
    if (oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _forget(oldWidget.secondaryAnimation);
      _listen(widget.secondaryAnimation);
      _set(_isCovered);
    }
  }

  @override
  void dispose() {
    _forget(widget.secondaryAnimation);
    super.dispose();
  }

  bool get _isCovered =>
      widget.secondaryAnimation.status != AnimationStatus.dismissed ||
      widget.secondaryAnimation.value > 0;

  void _onStatus(AnimationStatus status) => _update();

  void _set(bool covered) {
    if (_covered && !covered) {
      _shown++;
      _back = true;
      final page = widget.page;
      if (page != null) _again[page] = true;
    }
    _covered = covered;
  }

  void _update() {
    final covered = _isCovered;
    if (covered != _covered && mounted) setState(() => _set(covered));
  }

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: _covered,
    child: BreezeTvReveal(
      id: _shown,
      from: _back ? -left : widget.from ?? Offset.zero,
      duration: _back ? BreezeTvMotion.pageBack : widget.duration,
      atFirst: widget.from != null,
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: widget.child,
      ),
    ),
  );
}

/// Sent up by a [BreezeTvReveal] while it slides: what is drawn over the
/// page at a place measured in it (the focus ring) follows.
class BreezeTvMoved extends Notification {
  const BreezeTvMoved();
}

/// Breeze 3.4.1: on a TV, brings [child] in each time [id] changes: it
/// slides [BreezeTvMotion.travel] from the side [from] (1 to the right or
/// the bottom, -1 to the left or the top) under a veil of the background
/// colour that clears. One page moves as one picture, never two on screen.
///
/// It keeps its own clock: a frame counts for [_longestFrame] at most. The
/// first frames of a page are the slow ones on a TV (it is being built and
/// its covers decoded), and an animation that follows the wall clock would
/// be over before anything of it is seen.
///
/// With the TV's own « remove animations », a short fade. Nothing on a
/// phone.
class BreezeTvReveal extends StatefulWidget {
  const BreezeTvReveal({
    super.key,
    required this.id,
    required this.from,
    this.duration = BreezeTvMotion.pageIn,
    this.atFirst = false,
    required this.child,
  }) : along = null;

  /// What a list of choices shows (the rail, a strip, the categories of
  /// Settings): the choice at [place] comes from further [along] the list,
  /// or from before it.
  const BreezeTvReveal.along({
    super.key,
    required int place,
    required Axis this.along,
    this.duration = BreezeTvMotion.pageIn,
    required this.child,
  }) : id = place,
       from = along == Axis.horizontal
           ? const Offset(1, 0)
           : const Offset(0, 1),
       atFirst = false;

  final Object? id;
  final Offset from;
  final Axis? along;
  final Duration duration;

  /// Comes in when first built too.
  final bool atFirst;
  final Widget child;

  static const _longestFrame = Duration(milliseconds: 40);

  /// Where the first frame starts: a page already seen a little. That frame
  /// may stay long on a slow TV, and an empty one looks like a blink.
  static const _start = 0.1;

  @override
  State<BreezeTvReveal> createState() => _BreezeTvRevealState();
}

class _BreezeTvRevealState extends State<BreezeTvReveal>
    with SingleTickerProviderStateMixin {
  /// 0: far and veiled, 1: in place.
  final _progress = ValueNotifier<double>(1);
  late final Ticker _ticker = createTicker(_tick);
  var _last = Duration.zero;
  late Duration _duration;
  late Offset _from;

  @override
  void initState() {
    super.initState();
    _aim();
    if (widget.atFirst) _start();
  }

  @override
  void didUpdateWidget(BreezeTvReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final from = oldWidget.id;
    final to = widget.id;
    if (from == to) return;
    _aim();
    if (widget.along != null && from is int && to is int && to < from) {
      _from = -_from;
    }
    _start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _aim() {
    // The TV's own setting: BreezeTvLayer turns the app's on for all TVs.
    final still = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    _from = still ? Offset.zero : widget.from;
    _duration = still ? OngakuMotion.fast : widget.duration;
  }

  void _start() {
    if (!BreezeTvMotion.lite) return;
    _ticker.stop();
    _last = Duration.zero;
    _progress.value = BreezeTvReveal._start;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    var step = elapsed - _last;
    _last = elapsed;
    if (step > BreezeTvReveal._longestFrame) {
      step = BreezeTvReveal._longestFrame;
    }
    final next =
        _progress.value + step.inMicroseconds / _duration.inMicroseconds;
    _progress.value = math.min(1, next);
    const BreezeTvMoved().dispatch(context);
    if (next >= 1) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _Veil(
      _progress,
      Theme.of(context).scaffoldBackgroundColor,
    ),
    child: ValueListenableBuilder<double>(
      valueListenable: _progress,
      builder: (context, progress, child) => Transform.translate(
        offset:
            _from *
            (BreezeTvMotion.travel *
                (1 - OngakuMotion.curve.transform(progress))),
        child: child,
      ),
      // Its own layer: moving it does not paint it again.
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

/// The background colour over a page, clearing as it comes in: a fade
/// without an offscreen copy of the page (an Opacity would draw the whole
/// page twice on every frame).
class _Veil extends CustomPainter {
  _Veil(this.progress, this.color) : super(repaint: progress);

  final ValueNotifier<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = 1 - OngakuMotion.curve.transform(progress.value);
    if (alpha <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: color.a * alpha),
    );
  }

  @override
  bool shouldRepaint(_Veil old) =>
      old.progress != progress || old.color != color;
}
