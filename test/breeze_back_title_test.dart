// Breeze 3.4.1: on a page opened from another, the title stands to the
// right of the back arrow, on the same line (it was under it): the shared
// large title, Settings and the coloured pages of Explorer.
//
// Captures (skipped in a normal run):
//   flutter test test/breeze_back_title_test.dart --plain-name captures \
//     --dart-define=ONGAKU_SHOTS=true \
//     --dart-define=ONGAKU_SHOTS_DIR=/tmp/back-shots
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/ongaku/explore/explore_browse_page.dart';
import 'package:musify/ongaku/explore/explore_models.dart';
import 'package:musify/ongaku/navigation/ondea_navigation.dart';
import 'package:musify/ongaku/theme/ongaku_theme.dart';
import 'package:musify/ongaku/tv/tv_mode.dart';
import 'package:musify/ongaku/widgets/ongaku_page_parts.dart';
import 'package:musify/screens/settings_page.dart';
import 'package:musify/theme/app_themes.dart' as themes;

const _shots = bool.fromEnvironment('ONGAKU_SHOTS');
const _outDir = String.fromEnvironment(
  'ONGAKU_SHOTS_DIR',
  defaultValue: '/tmp/back-shots',
);

const _statusBar = 24.0;

void main() {
  late Directory directory;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    themes.brightness = Brightness.dark;
    // The real letters: a title's width decides whether it is cut.
    await _loadFonts();
    directory = await Directory.systemTemp.createTemp('breeze_back_title');
    Hive.init(directory.path);
    for (final name in ['settings', 'user', 'userNoBackup', 'cache']) {
      await Hive.openBox(name, bytes: Uint8List(0));
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => directory.path,
        );
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: _statusBar);
    addTearDown(tester.view.reset);
  }

  Widget app(Widget home, {double textScale = 1, TextDirection? direction}) =>
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: getOngakuTheme(getOngakuColorScheme(null, null))
            .copyWith(platform: TargetPlatform.android),
        locale: const Locale('fr'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: direction == null
              ? child!
              : Directionality(textDirection: direction, child: child!),
        ),
        home: home,
      );

  Widget titled(String title, {bool back = true, Widget? trailing}) => Scaffold(
    body: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: OngakuLargeTitle(
            title: title,
            showBack: back,
            trailing: trailing,
          ),
        ),
      ],
    ),
  );

  final arrow = find.byIcon(Icons.arrow_back_ios_new_rounded);

  /// The arrow and [title] share a line, the title after the arrow.
  void expectSideBySide(WidgetTester tester, String title) {
    expect(arrow, findsOneWidget, reason: title);
    final chevron = tester.getRect(arrow);
    final text = tester.getRect(find.text(title));
    expect(text.left, greaterThanOrEqualTo(chevron.right), reason: title);
    expect(
      (text.center.dy - chevron.center.dy).abs(),
      lessThan(3),
      reason: title,
    );
  }

  bool isCut(WidgetTester tester, String title) => tester
      .renderObject<RenderParagraph>(
        find.descendant(of: find.text(title), matching: find.byType(RichText)),
      )
      .didExceedMaxLines;

  testWidgets('a page title stands to the right of the back arrow', (
    tester,
  ) async {
    setSize(tester, const Size(360, 800));
    await tester.pumpWidget(app(titled('Réveil')));
    expectSideBySide(tester, 'Réveil');
    expect(tester.getSize(find.text('Réveil')).height, lessThan(45));
  });

  testWidgets('a page title is as high on the screen as a tab title', (
    tester,
  ) async {
    setSize(tester, const Size(360, 800));
    await tester.pumpWidget(app(titled('Accueil', back: false)));
    final tab = tester.getCenter(find.text('Accueil')).dy;
    final line = tester.getTopLeft(find.byType(Divider));
    await tester.pumpWidget(app(titled('Réveil')));
    expect(tester.getCenter(find.text('Réveil')).dy, closeTo(tab, 1));
    // The line under it too: both panes of the settings line up.
    expect(tester.getTopLeft(find.byType(Divider)).dy, closeTo(line.dy, 0.5));
    // The drawing of the arrow (6 inside its icon) starts where the line
    // and the cards of the page do.
    expect(tester.getRect(arrow).left + 6, closeTo(line.dx, 0.5));
  });

  testWidgets('the arrow keeps a comfortable touch target and goes back', (
    tester,
  ) async {
    setSize(tester, const Size(360, 800));
    await tester.pumpWidget(app(titled('Accueil', back: false)));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => titled('Réveil')))
        .ignore();
    await tester.pumpAndSettle();
    final target = tester.getRect(find.byTooltip('Retour'));
    expect(target.height, greaterThanOrEqualTo(44));
    expect(target.contains(tester.getCenter(arrow)), isTrue);
    await tester.tapAt(Offset(target.left + 4, target.bottom - 3));
    await tester.pumpAndSettle();
    expect(find.text('Réveil'), findsNothing);
    expect(find.text('Accueil'), findsOneWidget);
  });

  testWidgets('a long title gets smaller before it is cut', (tester) async {
    setSize(tester, const Size(360, 800));
    const button = SizedBox.square(key: ValueKey('button'), dimension: 44);
    // Fits next to the arrow: full size.
    await tester.pumpWidget(app(titled('Stockage')));
    expect(isCut(tester, 'Stockage'), isFalse);
    final full = tester.getSize(find.text('Stockage')).height;

    // Too wide at full size: smaller, all there, still on the arrow's line.
    const long = 'Statistiques d\'écoute';
    await tester.pumpWidget(app(titled(long)));
    expectSideBySide(tester, long);
    expect(isCut(tester, long), isFalse);
    expect(tester.getSize(find.text(long)).height, lessThan(full));

    // Far too long: cut, and the button on the right keeps its place.
    const endless = 'Un nom de dossier vraiment beaucoup trop long pour tenir';
    await tester.pumpWidget(app(titled(endless, trailing: button)));
    expectSideBySide(tester, endless);
    expect(isCut(tester, endless), isTrue);
    expect(
      tester.getRect(find.byKey(const ValueKey('button'))).right,
      closeTo(340, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'big letters and Hebrew: no overflow, the title after the arrow',
    (tester) async {
      setSize(tester, const Size(320, 640));
      await tester.pumpWidget(app(titled('Fichiers cachés'), textScale: 2));
      expectSideBySide(tester, 'Fichiers cachés');
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        app(titled('Réveil'), direction: TextDirection.rtl),
      );
      expect(
        tester.getRect(find.text('Réveil')).right,
        lessThanOrEqualTo(tester.getRect(arrow).left),
      );
    },
  );

  testWidgets('Settings: the title beside the arrow, which closes them', (
    tester,
  ) async {
    setSize(tester, const Size(390, 844));
    await tester.pumpWidget(
      app(const OndeaSettingsHost(child: SettingsPage())),
    );
    await tester.pumpAndSettle();
    expectSideBySide(tester, 'Paramètres');
    expect(find.byTooltip('Retour'), findsOneWidget);
    // The same height as on any other page: no empty line left above it.
    expect(tester.getCenter(arrow).dy, lessThan(_statusBar + 50));

    // A category's page too.
    await tester.tap(
      find.byKey(const ValueKey('ondea-settings-category-sound')),
    );
    await tester.pumpAndSettle();
    expectSideBySide(tester, 'Son');
  });

  testWidgets('Settings on an unfolded screen: one arrow, on the left pane', (
    tester,
  ) async {
    setSize(tester, const Size(1000, 800));
    await tester.pumpWidget(
      app(const OndeaSettingsHost(child: SettingsPage())),
    );
    await tester.pumpAndSettle();
    expectSideBySide(tester, 'Paramètres');
  });

  testWidgets('Settings on a TV keep no arrow', (tester) async {
    BreezeTv.active.value = true;
    addTearDown(() => BreezeTv.active.value = false);
    setSize(tester, const Size(960, 540));
    await tester.pumpWidget(
      app(const OndeaSettingsHost(child: SettingsPage())),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OngakuBackButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a coloured page of Explorer: same line too', (tester) async {
    setSize(tester, const Size(360, 800));
    for (final title in ['Chill', 'Nouveautés et sorties de la semaine']) {
      await tester.pumpWidget(app(_genre(title)));
      await tester.pumpAndSettle();
      final chevron = tester.getRect(arrow);
      final text = tester.getRect(find.text(title));
      expect(text.left, greaterThanOrEqualTo(chevron.right), reason: title);
      // The arrow is on the title's first line.
      expect(chevron.center.dy, greaterThan(text.top), reason: title);
      expect(chevron.center.dy, lessThan(text.top + 40), reason: title);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('captures', (tester) async {
    Directory(_outDir).createSync(recursive: true);
    final pages = <(String, Size, Widget)>[
      (
        'reglages',
        const Size(411, 760),
        const OndeaSettingsHost(child: SettingsPage()),
      ),
      ('categorie', const Size(411, 760), const SettingsPage(section: 'sound')),
      (
        'reglages-ouvert',
        const Size(840, 760),
        const OndeaSettingsHost(child: SettingsPage()),
      ),
      ('genre', const Size(411, 500), _genre('Chill')),
      (
        'genre-long',
        const Size(411, 500),
        _genre('Nouveautés et sorties de la semaine'),
      ),
      ('titre-long', const Size(360, 200), titled('Statistiques d\'écoute')),
      ('onglet', const Size(360, 200), titled('Accueil', back: false)),
    ];
    for (final (name, size, page) in pages) {
      setSize(tester, size);
      await tester.pumpWidget(RepaintBoundary(child: app(page)));
      await tester.pumpAndSettle();
      await _capture(tester, name);
      await tester.pumpWidget(const SizedBox());
    }
  }, skip: !_shots);
}

Widget _genre(String title) => ExploreBrowsePage(
  title: title,
  colors: const [Color(0xFF1FA2FF), Color(0xFF3F51B5)],
  icon: Icons.trending_up_rounded,
  cacheKey: 'back-title-$title',
  fetch: () async => const [
    ExploreSection(
      title: 'Playlists',
      items: [
        ExploreItem(kind: ExploreKind.playlist, id: 'PLfake', title: 'Fake'),
      ],
    ),
  ],
);

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$_outDir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'));
  for (final font in manifest as List) {
    final loader = FontLoader(font['family'] as String);
    for (final asset in font['fonts'] as List) {
      loader.addFont(rootBundle.load(asset['asset'] as String));
    }
    await loader.load();
  }
}
