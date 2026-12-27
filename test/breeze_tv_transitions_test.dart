// Breeze 3.4.1 (Orikami, 2026-12-27: « passer d'un écran à l'autre est très
// direct »): on a TV a page comes in with a short slide from the side it was
// called from, under a veil of the background that clears; Back brings the
// page under it from the other side, a little quicker. Still one page drawn
// at a time. The slide keeps its own clock: a slow TV that takes long to
// build the page shows the whole slide instead of only its end.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/theme/ongaku_theme.dart';
import 'package:musify/ongaku/tv/tv_focus.dart';
import 'package:musify/ongaku/tv/tv_mode.dart';
import 'package:musify/ongaku/tv/tv_motion.dart';
import 'package:musify/ongaku/tv/tv_strip.dart';
import 'package:musify/ongaku/tv/tv_widgets.dart';
import 'package:musify/theme/app_themes.dart' as themes;

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('breeze_tv_moves');
    Hive.init(directory.path);
    await Hive.openBox('settings');
    themes.brightness = Brightness.dark;
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  setUp(() => BreezeTv.debugSet(true));
  tearDown(() => BreezeTv.debugSet(false));

  Future<NavigatorState> app(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: getOngakuTheme(getOngakuColorScheme(null, null)),
        home: _page('first'),
      ),
    );
    return tester.state<NavigatorState>(find.byType(Navigator));
  }

  Offset at(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text));

  /// Frames of a TV that keeps up.
  Future<void> frames(WidgetTester tester, Duration time) async {
    for (var t = 0; t < time.inMilliseconds; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('the first page of the app does not move', (tester) async {
    await app(tester);
    expect(at(tester, 'first'), Offset.zero);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a page opened slides in from the right and lands', (
    tester,
  ) async {
    final navigator = await app(tester);
    unawaited(navigator.push(BreezePageRoute<void>(builder: (_) => _second)));
    await tester.pump();
    await tester.pump();
    final start = at(tester, 'second');
    expect(start.dy, 0);
    expect(start.dx, greaterThan(BreezeTvMotion.travel * 0.6));
    // Never an empty first frame: it may stay long on a slow TV.
    expect(start.dx, lessThan(BreezeTvMotion.travel));
    await frames(tester, const Duration(milliseconds: 80));
    final middle = at(tester, 'second').dx;
    expect(middle, inExclusiveRange(0, start.dx));
    await frames(tester, BreezeTvMotion.pageIn);
    expect(at(tester, 'second'), Offset.zero);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a slow frame does not eat the slide', (tester) async {
    final navigator = await app(tester);
    unawaited(navigator.push(BreezePageRoute<void>(builder: (_) => _second)));
    await tester.pump();
    await tester.pump();
    // The page took half a second to draw: longer than the whole slide.
    await tester.pump(const Duration(milliseconds: 500));
    expect(at(tester, 'second').dx, greaterThan(2));
    await frames(tester, BreezeTvMotion.pageIn);
    expect(at(tester, 'second'), Offset.zero);
  });

  testWidgets('Back: the page under comes from the left, quicker', (
    tester,
  ) async {
    final navigator = await app(tester);
    unawaited(navigator.push(BreezePageRoute<void>(builder: (_) => _second)));
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pump();
    await tester.pump();
    // Never two pages at once.
    expect(find.text('second', skipOffstage: false), findsNothing);
    final start = at(tester, 'first');
    expect(start.dy, 0);
    expect(start.dx, lessThan(-BreezeTvMotion.travel * 0.6));
    expect(BreezeTvMotion.pageBack, lessThan(BreezeTvMotion.pageIn));
    await frames(tester, BreezeTvMotion.pageBack);
    expect(at(tester, 'first'), Offset.zero);
  });

  testWidgets('the player rises from the bottom; closing it, the page comes '
      'back from above', (tester) async {
    final navigator = await app(tester);
    unawaited(navigator.push(BreezeTvRiseRoute<void>(builder: (_) => _second)));
    await tester.pump();
    await tester.pump();
    expect(at(tester, 'second').dx, 0);
    expect(at(tester, 'second').dy, greaterThan(BreezeTvMotion.travel * 0.6));
    await tester.pumpAndSettle();
    expect(at(tester, 'second'), Offset.zero);
    navigator.pop();
    await tester.pump();
    await tester.pump();
    expect(at(tester, 'first').dx, 0);
    expect(at(tester, 'first').dy, lessThan(-BreezeTvMotion.travel * 0.6));
    await tester.pumpAndSettle();
    expect(at(tester, 'first'), Offset.zero);
  });

  testWidgets('« remove animations » of the TV: a short fade, no slide', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final navigator = await app(tester);
    unawaited(navigator.push(BreezePageRoute<void>(builder: (_) => _second)));
    await tester.pump();
    await tester.pump();
    expect(at(tester, 'second'), Offset.zero);
    await frames(tester, const Duration(milliseconds: 160));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the ring of the remote lands with the page', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: getOngakuTheme(getOngakuColorScheme(null, null)),
        builder: (context, child) => BreezeTvFocusRing(child: child!),
        home: _page('first'),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        BreezePageRoute<void>(
          builder: (_) => Scaffold(
            body: Center(
              child: TextButton(
                autofocus: true,
                onPressed: () {},
                child: const Text('second'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<BreezeTvRingPainter>()
        .single;
    expect(ring.rect!.center, tester.getCenter(find.byType(TextButton)));
  });

  testWidgets('a phone has none of it', (tester) async {
    BreezeTv.debugSet(false);
    await tester.pumpWidget(
      const MaterialApp(
        home: BreezeTvReveal(id: 1, from: Offset(1, 0), child: Text('a')),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: BreezeTvReveal(id: 2, from: Offset(1, 0), child: Text('b')),
      ),
    );
    await tester.pump();
    expect(at(tester, 'b').dx, 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('under a strip, the content follows the way along the pills', (
    tester,
  ) async {
    BreezeTvStripEntry entry(String id) => BreezeTvStripEntry(
      id: id,
      icon: Icons.star,
      label: 'pill $id',
      builder: (_) => BreezeTvPage(children: [Text('content $id')]),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: getOngakuTheme(getOngakuColorScheme(null, null)),
        home: BreezeTvStripPage(entries: [entry('a'), entry('b')]),
      ),
    );
    await tester.pumpAndSettle();
    final home = at(tester, 'content a');
    await tester.tap(find.text('pill b'));
    await tester.pump();
    await tester.pump();
    expect(at(tester, 'content b').dx, greaterThan(home.dx));
    expect(at(tester, 'content b').dy, home.dy);
    // The pills themselves stay in place.
    await tester.pumpAndSettle();
    expect(at(tester, 'content b'), home);
    await tester.tap(find.text('pill a'));
    await tester.pump();
    await tester.pump();
    expect(at(tester, 'content a').dx, lessThan(home.dx));
    await tester.pumpAndSettle();
    expect(at(tester, 'content a'), home);
  });
}

Widget _page(String text) => Scaffold(
  body: Align(alignment: Alignment.topLeft, child: Text(text)),
);

final _second = _page('second');
