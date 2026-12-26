/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

/// Breeze 3.4 (Orikami, 2026-12-27: elements of Cirrus in Breeze): the
/// showcase of Accueil on a TV. The card the remote rests on is shown large
/// above the shelves: its cover at the top right, melting into the page,
/// and its title and artist beside it.
///
/// * [BreezeTvShowcase]: what is shown. A card tells it when it has the
///   remote (`BreezeTvCard`); it changes once the remote has rested
///   [BreezeTvShowcase.rest], never while it moves along a shelf.
/// * [BreezeTvShowcaseHeader]: the texts, pinned above the shelves. Its own
///   buttons (Lire, Ouvrir le lecteur) show while the remote is on them.
/// * [BreezeTvShowcaseBackdrop]: the cover, behind the page, up to the
///   screen's edges ([BreezeTvBleed]).
///
/// Cheap to draw: nothing moves at rest, no blur and no shader mask (two
/// gradients of the page's colour lie over the cover), the cover is decoded
/// before it comes in, at the size shown.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/theme/ongaku_motion.dart';
import 'package:musify/ongaku/tv/tv_motion.dart' show BreezeTvBleed;
import 'package:musify/ongaku/tv/tv_widgets.dart';
import 'package:musify/ongaku/widgets/ongaku_page_parts.dart'
    show OngakuCoverImage;

/// What the showcase shows.
@immutable
class BreezeTvShowcaseItem {
  const BreezeTvShowcaseItem({
    required this.artwork,
    required this.title,
    this.subtitle,
    this.eyebrow = '',
  });

  final Widget artwork;

  /// Over the title of what the showcase shows by itself (« À l'écoute »);
  /// a card has none: its row's title is right under it.
  final String eyebrow;
  final String title;
  final String? subtitle;

  /// The cover's address, else what the artwork is (a mix, a tile).
  Object get art {
    final artwork = this.artwork;
    return artwork is OngakuCoverImage
        ? artwork.url ?? ''
        : (artwork.runtimeType, title);
  }

  bool sameAs(BreezeTvShowcaseItem? other) =>
      other != null &&
      other.eyebrow == eyebrow &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.art == art;
}

/// The card shown large, or none while the remote is on the showcase's own
/// buttons.
class BreezeTvShowcase extends ChangeNotifier {
  /// The remote rests this long on a card before it is shown.
  static const rest = Duration(milliseconds: 300);

  static const imageFade = Duration(milliseconds: 240);
  static const textFade = Duration(milliseconds: 160);

  /// The showcase of the page around [context], if it has one.
  static BreezeTvShowcase? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BreezeTvShowcaseScope>()?.showcase;

  BreezeTvShowcaseItem? get card => _card;
  BreezeTvShowcaseItem? _card;
  BreezeTvShowcaseItem? _next;
  Timer? _timer;

  /// The remote is on the card of [item] (called again each time the card
  /// is drawn: the same item changes nothing).
  void select(BreezeTvShowcaseItem item) {
    if (item.sameAs(_timer == null ? _card : _next)) return;
    _next = item;
    _timer?.cancel();
    _timer = Timer(rest, () {
      _timer = null;
      _card = _next;
      notifyListeners();
    });
  }

  /// The remote is on the showcase's own buttons: at once (the button it
  /// is on must show).
  void home() {
    _timer?.cancel();
    _timer = null;
    if (_card == null) return;
    _card = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Lends the showcase to the cards of its page.
class BreezeTvShowcaseScope extends InheritedWidget {
  const BreezeTvShowcaseScope({
    super.key,
    required this.showcase,
    required super.child,
  });

  final BreezeTvShowcase showcase;

  @override
  bool updateShouldNotify(BreezeTvShowcaseScope old) =>
      old.showcase != showcase;
}

/// The texts of the showcase, pinned above the shelves (a page's `header`):
/// [home] with its [buttons] while the remote is on them, else the card.
class BreezeTvShowcaseHeader extends StatelessWidget {
  const BreezeTvShowcaseHeader({
    super.key,
    required this.showcase,
    required this.home,
    required this.buttons,
  });

  final BreezeTvShowcase showcase;
  final BreezeTvShowcaseItem home;

  /// [BreezeTvButton]s, at most two.
  final List<Widget> buttons;

  static const double _height = 188;

  /// Room at the right for the cover.
  static const double _coverRoom = 250;

  @override
  Widget build(BuildContext context) {
    // Large system text: the showcase grows with it.
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(
      1.0,
      1.5,
    );
    return SizedBox(
      height: _height * scale,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          TvMetrics.pageStart,
          0,
          _coverRoom,
          12,
        ),
        child: ListenableBuilder(
          listenable: showcase,
          builder: (context, _) {
            final card = showcase.card;
            return Stack(
              fit: StackFit.expand,
              children: [
                // Always there: the remote comes back to its buttons with
                // Up (an Opacity of 0 draws nothing).
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (inside) {
                    if (inside) showcase.home();
                  },
                  child: AnimatedOpacity(
                    opacity: card == null ? 1 : 0,
                    duration: BreezeTvShowcase.textFade,
                    child: BreezeTvRow.custom(
                      itemCount: buttons.length,
                      child: _Texts(
                        key: const ValueKey('breeze-tv-showcase-home'),
                        item: home,
                        buttons: buttons,
                      ),
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: BreezeTvShowcase.textFade,
                  child: card == null
                      ? const SizedBox.expand()
                      : _Texts(
                          key: ValueKey((card.title, card.subtitle, card.art)),
                          item: card,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Texts extends StatelessWidget {
  const _Texts({super.key, required this.item, this.buttons = const []});

  final BreezeTvShowcaseItem item;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final subtitle = item.subtitle;
    return Align(
      alignment: Alignment.bottomLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.eyebrow.isNotEmpty) ...[
            Text(
              item.eyebrow.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: TvMetrics.heroTitle,
              height: 1.08,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: colorScheme.onSurface,
            ),
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface.withValues(alpha: 0.68),
              ),
            ),
          ],
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 16),
            // On one line, whatever the language and the text size.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, button) in buttons.indexed) ...[
                    if (index > 0) const SizedBox(width: 14),
                    BreezeTvRowItem(index: index, child: button),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The cover of the showcase, behind the page (a page's `backdrop`).
class BreezeTvShowcaseBackdrop extends StatefulWidget {
  const BreezeTvShowcaseBackdrop({
    super.key,
    required this.showcase,
    required this.home,
    required this.large,
  });

  final BreezeTvShowcase showcase;
  final BreezeTvShowcaseItem home;

  /// A card's artwork as it is shown here (a tile without its words).
  final Widget Function(BuildContext context, Widget artwork) large;

  /// Side of the cover; its lower part, under the shelves, is not drawn.
  static const double side = 430;
  static const double height = 330;

  @override
  State<BreezeTvShowcaseBackdrop> createState() =>
      _BreezeTvShowcaseBackdropState();
}

class _BreezeTvShowcaseBackdropState extends State<BreezeTvShowcaseBackdrop> {
  /// The longest wait for a cover: after it, the change is made anyway.
  static const _patience = Duration(milliseconds: 500);

  late BreezeTvShowcaseItem _shown = _wanted;
  BreezeTvShowcaseItem? _coming;
  Timer? _timer;

  BreezeTvShowcaseItem get _wanted => widget.showcase.card ?? widget.home;

  @override
  void initState() {
    super.initState();
    widget.showcase.addListener(_follow);
  }

  @override
  void didUpdateWidget(BreezeTvShowcaseBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showcase != widget.showcase) {
      oldWidget.showcase.removeListener(_follow);
      widget.showcase.addListener(_follow);
    }
    _follow();
  }

  @override
  void dispose() {
    widget.showcase.removeListener(_follow);
    _timer?.cancel();
    super.dispose();
  }

  void _follow() {
    final wanted = _wanted;
    if (wanted.art == (_coming ?? _shown).art) return;
    _coming = wanted;
    _timer?.cancel();
    void show() {
      if (!mounted || _coming != wanted) return;
      _timer?.cancel();
      _timer = null;
      _coming = null;
      setState(() => _shown = wanted);
    }

    // Decoded first, so it fades in whole.
    final artwork = widget.large(context, wanted.artwork);
    final url = artwork is OngakuCoverImage ? artwork.url : null;
    if (url == null || url.isEmpty) {
      _timer = Timer(Duration.zero, show);
      return;
    }
    _timer = Timer(_patience, show);
    unawaited(
      precacheImage(
        OngakuCoverImage.sized(
          url,
          const Size.square(BreezeTvShowcaseBackdrop.side),
          MediaQuery.devicePixelRatioOf(context),
        ),
        context,
        onError: (_, _) {},
      ).then((_) => show()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bleed = BreezeTvBleed.of(context);
    final background = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -bleed.top,
          right: -bleed.right,
          width: BreezeTvShowcaseBackdrop.side,
          height: BreezeTvShowcaseBackdrop.height,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedSwitcher(
                        duration: BreezeTvShowcase.imageFade,
                        switchInCurve: OngakuMotion.curve,
                        layoutBuilder: (current, previous) => Stack(
                          fit: StackFit.expand,
                          children: [...previous, ?current],
                        ),
                        child: OverflowBox(
                          key: ValueKey(_shown.art),
                          alignment: Alignment.topCenter,
                          minHeight: BreezeTvShowcaseBackdrop.side,
                          maxHeight: BreezeTvShowcaseBackdrop.side,
                          child: widget.large(context, _shown.artwork),
                        ),
                      ),
                      // The page's colour over its left and lower edges.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: _melt(background),
                            stops: _stops(0, 0.85),
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: _melt(background),
                            stops: _stops(0, 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// [color] clearing with an ease at both ends: a straight ramp shows a line
/// where it starts.
List<Color> _melt(Color color) => [
  for (var i = 0; i <= _meltSteps; i++)
    color.withValues(alpha: 1 - Curves.easeInOut.transform(i / _meltSteps)),
];

List<double> _stops(double from, double to) => [
  for (var i = 0; i <= _meltSteps; i++) from + (to - from) * i / _meltSteps,
];

const _meltSteps = 8;

/// A tile as the showcase draws it: its colours, and its icon large.
class BreezeTvShowcaseTile extends StatelessWidget {
  const BreezeTvShowcaseTile({super.key, required this.colors, this.icon});

  final List<Color> colors;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors.length > 1 ? colors : [colors.first, colors.first],
      ),
    ),
    // In the part the page's colour leaves clear.
    child: Align(
      alignment: const Alignment(0.55, -0.42),
      child: Icon(icon, size: 170, color: Colors.white.withValues(alpha: 0.3)),
    ),
  );
}
