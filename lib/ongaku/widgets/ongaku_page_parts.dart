/*
 *     Ongaku — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/l10n/navigation_strings.dart';
import 'package:musify/ongaku/profils/profils_sheet.dart';
import 'package:musify/ongaku/theme/ongaku_motion.dart';
import 'package:musify/ongaku/tv/tv_focus.dart';
import 'package:musify/ongaku/tv/tv_motion.dart';
import 'package:musify/utilities/artwork_provider.dart';

/// Side margin of Apple Music pages, wider on open screens.
double ongakuPageMargin(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 600 ? 32 : 20;

/// Large page title with a hairline under it and an optional round button
/// on its right, like the Apple Music Android tabs.
class OngakuLargeTitle extends StatelessWidget {
  const OngakuLargeTitle({
    super.key,
    required this.title,
    this.trailing,
    this.showBack = false,
    this.includeStatusBar = true,
    this.parentInset = 0,
  });

  final String title;
  final Widget? trailing;

  /// Pushed pages: a back chevron on the left of the title.
  final bool showBack;

  /// False when a parent (an AppBar) already leaves room for the status bar.
  final bool includeStatusBar;

  /// Horizontal padding a parent already applies, subtracted from the page
  /// margin so every title lines up.
  final double parentInset;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final margin = (ongakuPageMargin(context) - parentInset).clamp(0.0, 64.0);
    final top = includeStatusBar ? MediaQuery.paddingOf(context).top : 0.0;
    // The chevron's touch target starts in the page margin; its drawing (6
    // inside the icon) starts where the hairline does.
    final reach = math.min<double>(margin, showBack ? 16 : 0);
    final style = TextStyle(
      fontFamily: 'Inter',
      color: colorScheme.onSurface,
      fontSize: 34,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.1,
      height: 1.1,
    );

    return Padding(
      // The chevron's row is taller than the title: 4 less above it, and
      // the title is as high on the screen as a tab's.
      padding: EdgeInsets.only(top: top + (showBack ? 24 : 28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: margin - reach,
              end: margin,
            ),
            child: Row(
              children: [
                if (showBack) OngakuBackButton(inset: math.max(0, reach - 6)),
                Expanded(
                  child: showBack
                      ? _BesideBackTitle(title, style: style)
                      : Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                ),
                ?trailing,
              ],
            ),
          ),
          Padding(
            // Under a chevron's row too, the hairline is as high as a tab's.
            padding: EdgeInsets.fromLTRB(
              margin,
              showBack ? 7.4 : 10,
              margin,
              0,
            ),
            child: Divider(
              height: 1,
              thickness: 0.5,
              color: colorScheme.onSurface.withValues(alpha: 0.18),
            ),
          ),
        ],
      ),
    );
  }
}

/// The title next to the back chevron, which takes some of its room: a
/// title too wide gets smaller, down to [_smallest], before it is cut.
class _BesideBackTitle extends StatelessWidget {
  const _BesideBackTitle(this.title, {required this.style});

  final String title;
  final TextStyle style;

  static const _smallest = 25.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: title,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final width = painter.width;
        painter.dispose();
        final full = style.fontSize!;
        final size = width <= constraints.maxWidth
            ? full
            // A hair under what fits, for the rounding of the letters.
            : math.max(_smallest, full * constraints.maxWidth / width * 0.99);
        return Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(
            fontSize: size,
            letterSpacing: style.letterSpacing! * size / full,
          ),
        );
      },
    );
  }
}

/// Back chevron in the accent colour, lined up with the page margin.
class OngakuBackButton extends StatelessWidget {
  const OngakuBackButton({super.key, this.inset = 0});

  /// Touch room before the chevron, taken in the page margin.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = NavigationStrings.of(context).back;
    final onBack = OngakuBackScope.maybeOf(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: OngakuPressable(
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(inset, 11, 12, 11),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 22,
                color: colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Around a page that is not a route (Settings opened from Home): its back
/// chevron runs [onBack] instead of closing the route.
class OngakuBackScope extends InheritedWidget {
  const OngakuBackScope({
    super.key,
    required this.onBack,
    required super.child,
  });

  final VoidCallback onBack;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OngakuBackScope>()?.onBack;

  @override
  bool updateShouldNotify(OngakuBackScope oldWidget) => false;
}

/// Round button next to Home's title. Breeze 3.0: the avatar of the
/// profile in use, opening the profiles sheet (statistics are one row).
class OngakuYouButton extends StatelessWidget {
  const OngakuYouButton({super.key});

  // Breeze 3.0: « Vous » is the profile in use (its avatar); the profiles
  // sheet it opens has the listening statistics row (lib/ongaku/profils/).
  @override
  Widget build(BuildContext context) => const BreezeProfilButton();
}

/// A round button in the theme's colour, next to a large title.
class OngakuCircleButton extends StatelessWidget {
  const OngakuCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: OngakuPressable(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.primary.withValues(alpha: 0.16),
            ),
            child: Icon(icon, size: 24, color: colorScheme.primary),
          ),
        ),
      ),
    );
  }
}

/// Bold section title, with a chevron when it opens a full list.
class OngakuSectionTitle extends StatelessWidget {
  const OngakuSectionTitle({
    super.key,
    required this.title,
    this.onTap,
    this.shrinkToFit = false,
  });

  final String title;
  final VoidCallback? onTap;

  /// Long titles next to action buttons shrink a little instead of being
  /// cut ("Playlists personnali…").
  final bool shrinkToFit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final margin = ongakuPageMargin(context);
    final style = TextStyle(
      fontFamily: 'Inter',
      color: colorScheme.onSurface,
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(margin, 26, margin, 12),
      // Breeze 3.0: reachable with a TV remote.
      child: BreezeTvFocusable(
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: shrinkToFit
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(title, style: style, maxLines: 1),
                      )
                    : Text(
                        title,
                        style: style,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 28,
                  color: colorScheme.onSurface.withValues(alpha: 0.45),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal shelf of items with the page margins, snapping per item.
class OngakuShelf extends StatelessWidget {
  const OngakuShelf({
    super.key,
    required this.height,
    required this.itemWidth,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 14,
  });

  final double height;
  final double itemWidth;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final margin = ongakuPageMargin(context);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: margin),
        physics: const BouncingScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, __) => SizedBox(width: gap),
        itemBuilder: (context, index) =>
            SizedBox(width: itemWidth, child: itemBuilder(context, index)),
      ),
    );
  }
}

/// Number of shelf items visible at once, Apple Music style.
double ongakuShelfItemWidth(
  BuildContext context, {
  required double phone,
  required double wide,
  double gap = 14,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final margin = ongakuPageMargin(context);
  final visible = width >= 600 ? wide : phone;
  // A slice of the next item peeks in so it reads as scrollable.
  return (width - margin - gap * visible.floor()) / visible;
}

/// Pressable wrapper that shrinks slightly under the finger.
class OngakuPressable extends StatefulWidget {
  const OngakuPressable({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<OngakuPressable> createState() => _OngakuPressableState();
}

class _OngakuPressableState extends State<OngakuPressable> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    // Breeze 3.0: reachable with a TV remote (a no-op elsewhere).
    return BreezeTvFocusable(
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: OngakuMotion.fast,
          curve: OngakuMotion.curve,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Square artwork with a title and subtitle underneath.
class OngakuSquareTile extends StatelessWidget {
  const OngakuSquareTile({
    super.key,
    required this.artwork,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final Widget artwork;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OngakuPressable(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(10),
              child: artwork,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.55),
                fontSize: 13,
              ),
            ),
        ],
      ),
    );
  }
}

/// Artwork filling its box, with a neutral placeholder when missing.
class OngakuCoverImage extends StatelessWidget {
  const OngakuCoverImage(this.url, {super.key, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  /// Breeze 3.1.1: on a TV, decoded at the size shown, never whole (a
  /// 1280 px cover in a 130 dp card is 3.5 MB of graphics memory).
  static ImageProvider sized(String url, Size box, double devicePixelRatio) {
    final provider = ArtworkProvider.get(url);
    final size = breezeTvDecodeSize(box.width, box.height, devicePixelRatio);
    return size == null
        ? provider
        : ResizeImage(provider, width: size.width, height: size.height);
  }

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null || url.isEmpty) return const _CoverPlaceholder();
    if (!BreezeTvMotion.lite) return _image(ArtworkProvider.get(url));
    return LayoutBuilder(
      builder: (context, box) => _image(
        sized(url, box.biggest, MediaQuery.devicePixelRatioOf(context)),
      ),
    );
  }

  Widget _image(ImageProvider provider) => Image(
    image: provider,
    fit: fit,
    width: double.infinity,
    height: double.infinity,
    gaplessPlayback: true,
    errorBuilder: (_, __, ___) => const _CoverPlaceholder(),
  );
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colorScheme.onSurface.withValues(alpha: 0.08),
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          size: 40,
          color: colorScheme.onSurface.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}

/// Tall "Replay" card: a bright gradient with the period, the minutes and
/// the artists heard most, like Apple Music Replay.
class OngakuReplayCard extends StatelessWidget {
  const OngakuReplayCard({
    super.key,
    required this.title,
    required this.caption,
    required this.subtitle,
    required this.colors,
    this.onTap,
  });

  final String title;
  final String caption;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return OngakuPressable(
      onTap: onTap,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(14),
        // The card keeps its height (even on a landscape phone): very
        // large system text (Android allows up to 200 %) is held at 140 %
        // inside it.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: _replayBody(),
        ),
      ),
    );
  }

  Widget _replayBody() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Replay',
              style: TextStyle(
                fontFamily: 'Inter',
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const Spacer(),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 14,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Room at the end of a page for the glass bars that float over it (the
/// page's bottom inset, which the shell sets to the bars' height). Pages
/// that end with Musify's MiniPlayerBottomSpace already have it.
class OndeaBottomInset extends StatelessWidget {
  const OndeaBottomInset({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
  );
}
