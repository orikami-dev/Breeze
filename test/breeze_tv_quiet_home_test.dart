// Breeze 3.4.1: a TV asks YouTube for little. Accueil's songs once a day
// (it was up to 41 requests at each part of the day, and again at every
// opening while nothing came back), nothing at all while YouTube refuses,
// and a refusal remembered when Breeze is opened again.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:musify/ongaku/home/home_feed.dart';
import 'package:musify/ongaku/lecteur/youtube_calm.dart';

Map<String, dynamic> _song(int i) => {
  'ytid': 'song${i.toString().padLeft(7, '0')}',
  'title': 'Song $i',
  'artist': 'Artist ${i % 6}',
};

class _Source implements HomeFeedSource {
  int asked = 0;
  bool answers = true;

  @override
  Future<List<Map>> recommendations(String key, List<Map> seeds) async {
    asked++;
    return answers ? [for (var i = 100; i < 112; i++) _song(i)] : const [];
  }

  @override
  Future<Map?> artistProfile(String id, String name) async => null;
}

void main() {
  late Directory dir;
  late DateTime now;
  late _Source source;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('breeze_quiet');
    Hive.init(dir.path);
    await Hive.openBox('cache');
    now = DateTime.now();
    source = _Source();
    BreezeYoutubeCalm.reset();
    BreezeYoutubeCalm.clock = () => now;
    HomeFeedController.songsFirst = Duration.zero;
  });

  tearDown(() async {
    BreezeYoutubeCalm.reset();
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  HomeFeedController controller({bool sparing = true}) => HomeFeedController(
    topSongs: () => const [],
    recent: () => [for (var i = 0; i < 12; i++) _song(i)],
    isOffline: () => false,
    source: source,
    sparing: sparing,
    clock: () => now,
  );

  /// Accueil opened, and left open long enough.
  Future<void> opened() async {
    final home = controller();
    await home.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    while (home.loading) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    home.dispose();
  }

  group("a TV's Accueil", () {
    test('once a day, not at each opening', () async {
      await opened();
      final first = source.asked;
      expect(first, greaterThan(0));

      // Whatever the hour, the same day asks nothing more.
      final day = DateTime(now.year, now.month, now.day);
      for (final hour in [1, 9, 14, 23]) {
        now = day.add(Duration(hours: hour));
        await opened();
      }
      expect(source.asked, first);

      now = day.add(const Duration(days: 1, hours: 9));
      await opened();
      expect(source.asked, greaterThan(first));
    });

    test('nothing came back: not asked again at the next opening', () async {
      await opened();
      now = now.add(const Duration(days: 1));
      source
        ..answers = false
        ..asked = 0;
      await opened();
      final tried = source.asked;
      expect(tried, greaterThan(0));
      now = now.add(const Duration(minutes: 20));
      await opened();
      expect(source.asked, tried);
      now = now.add(const Duration(hours: 1));
      await opened();
      expect(source.asked, greaterThan(tried));
    });

    test('nothing while YouTube refuses the songs', () async {
      BreezeYoutubeCalm.refused();
      final home = controller();
      await home.refresh();
      expect(source.asked, 0);
      expect(home.loading, isFalse);
    });

    test('the first minute is for the songs: the last copy shows, its '
        'renewal waits, and is dropped if YouTube refuses one', () async {
      await controller().refresh();
      now = now.add(const Duration(days: 1));
      source.asked = 0;
      HomeFeedController.songsFirst = const Duration(milliseconds: 60);

      final left = controller();
      await left.refresh();
      expect(left.feed!.mixes, isNotEmpty);
      left.dispose();
      final refused = controller();
      await refused.refresh();
      BreezeYoutubeCalm.refused();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(source.asked, 0);
      refused.dispose();

      BreezeYoutubeCalm.served();
      final home = controller();
      await home.refresh();
      expect(source.asked, 0);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(source.asked, greaterThan(0));
      home.dispose();
    });

    test('nothing to show yet: no wait', () async {
      HomeFeedController.songsFirst = const Duration(minutes: 1);
      await controller().refresh();
      expect(source.asked, greaterThan(0));
    });

    test('a phone goes on as before', () async {
      BreezeYoutubeCalm.refused();
      await controller(sparing: false).refresh();
      expect(source.asked, greaterThan(0));
    });
  });

  group('the pause', () {
    test('is remembered when Breeze is opened again', () async {
      BreezeYoutubeCalm.refused();
      await pumpEventQueue();
      BreezeYoutubeCalm.forgetMemory();
      expect(BreezeYoutubeCalm.on, isTrue);
      now = now.add(BreezeYoutubeCalm.rest);
      expect(BreezeYoutubeCalm.on, isFalse);
    });

    test('a song served ends it for good', () async {
      BreezeYoutubeCalm.refused();
      await pumpEventQueue();
      BreezeYoutubeCalm.served();
      await pumpEventQueue();
      BreezeYoutubeCalm.forgetMemory();
      expect(BreezeYoutubeCalm.on, isFalse);
      expect(BreezeYoutubeCalm.lasting, isFalse);
    });

    test('grows while YouTube goes on refusing, up to an hour', () {
      Duration length() {
        BreezeYoutubeCalm.refused();
        final from = now;
        while (BreezeYoutubeCalm.on) {
          now = now.add(const Duration(minutes: 1));
        }
        return now.difference(from);
      }

      expect(
        [for (var i = 0; i < 6; i++) length().inMinutes],
        [5, 10, 20, 40, 60, 60],
      );
      // Refused again much later: a new story.
      now = now.add(const Duration(hours: 3));
      expect(length().inMinutes, 5);
    });

    test('several refusals during a pause do not make it longer than one', () {
      BreezeYoutubeCalm.refused();
      BreezeYoutubeCalm.refused();
      BreezeYoutubeCalm.refused();
      now = now.add(BreezeYoutubeCalm.rest);
      expect(BreezeYoutubeCalm.on, isFalse);
    });

    test('lasting: refused more than once, until a song is served', () {
      expect(BreezeYoutubeCalm.lasting, isFalse);
      BreezeYoutubeCalm.refused();
      expect(BreezeYoutubeCalm.lasting, isFalse);
      BreezeYoutubeCalm.refused();
      expect(BreezeYoutubeCalm.lasting, isTrue);
      BreezeYoutubeCalm.served();
      expect(BreezeYoutubeCalm.lasting, isFalse);
    });

    test('a damaged or future memory is ignored', () async {
      for (final raw in [
        '{"until":"x"}',
        '[1]',
        '{"until":"2999-01-01T00:00:00.000","minutes":5,"count":1}',
      ]) {
        await Hive.box('cache').put('breeze_youtube_calm', raw);
        BreezeYoutubeCalm.forgetMemory();
        expect(BreezeYoutubeCalm.on, isFalse, reason: raw);
      }
    });
  });
}
