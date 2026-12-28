// Breeze 3.4.1: downloads while YouTube refuses the requests. Seen on
// Orikami's TV: 55 downloads left waiting started again a few seconds after
// each opening, sixty requests refused in a minute, and three openings like
// that would have dropped them for good.
import 'package:flutter_test/flutter_test.dart';
import 'package:musify/ongaku/lecteur/youtube_calm.dart';
import 'package:musify/ongaku/storage/download_flow.dart';
import 'package:musify/ongaku/storage/download_queue.dart';

String _id(int i) => 'song${i.toString().padLeft(7, '0')}';

Map<String, dynamic> _song(int i) => {'ytid': _id(i), 'title': 'Song $i'};

void main() {
  late MemoryDownloadQueueStore store;
  late bool refusing;
  late List<String> asked;

  setUp(() {
    store = MemoryDownloadQueueStore();
    refusing = false;
    asked = [];
  });

  DownloadTracker tracker() => DownloadTracker(
    store,
    slots: DownloadSlots(capacity: () => 3),
    refusing: () => refusing,
  );

  /// YouTube refuses everything from the first request.
  Future<bool> refused(Map song) async {
    asked.add(song['ytid'] as String);
    refusing = true;
    return false;
  }

  Future<int> resume(
    DownloadTracker tracker,
    Future<bool> Function(Map song) fetch, {
    Future<void> Function()? between,
  }) => tracker.resume(
    download: (song) => tracker.track(song, () => fetch(song)),
    isDone: (_) => false,
    canContinue: () => !refusing,
    between: between,
  );

  test('55 left waiting: one request, then they wait; none is lost', () async {
    store.songs = [for (var i = 0; i < 55; i++) _song(i)];
    for (var opening = 0; opening < 5; opening++) {
      refusing = false;
      asked.clear();
      await resume(tracker(), refused);
      expect(asked, [_id(0)]);
      expect(store.songs, hasLength(55));
    }
    // Later YouTube serves them again.
    refusing = false;
    final after = tracker();
    await resume(after, (song) async => true);
    expect(store.songs, isEmpty);
    expect(after.pending.value, 0);
  });

  test('a playlist that was downloading keeps its songs', () async {
    store.playlists = [
      {
        'ytid': 'PL1',
        'title': 'P',
        'list': [for (var i = 0; i < 9; i++) _song(i)],
      },
    ];
    await resume(tracker(), refused);
    expect(asked, hasLength(1));
    expect(store.playlists, hasLength(1));
  });

  test('a playlist asked now: once refused, its other songs wait without a '
      'request, and stay in the queue', () async {
    final downloads = tracker();
    for (var i = 0; i < 12; i++) {
      final ok = await runCancellableDownload(
        () => false,
        () => downloads.track(_song(i), () => refused(_song(i))),
      );
      expect(ok, isFalse);
    }
    expect(asked, hasLength(1));
    expect(store.songs, hasLength(12));
    expect(downloads.pending.value, 12);
  });

  test('a song someone downloads by hand is still asked for', () async {
    refusing = true;
    final ok = await tracker().track(_song(1), () async {
      asked.add(_id(1));
      return true;
    });
    expect(ok, isTrue);
    expect(asked, hasLength(1));
    expect(store.songs, isEmpty);
  });

  test('a song that fails for another reason still leaves after three '
      'tries', () async {
    store.songs = [_song(1)];
    for (var i = 0; i < 3; i++) {
      await resume(tracker(), (song) async => false);
    }
    expect(store.songs, isEmpty);
  });

  test('a rest between two songs, none before the first; a refusal or '
      'offline mode during it ends the round', () async {
    store.songs = [_song(1), _song(2), _song(3)];
    var rests = 0;
    await resume(
      tracker(),
      (song) async {
        asked.add(song['ytid'] as String);
        return true;
      },
      between: () async {
        rests++;
        if (rests == 2) refusing = true;
      },
    );
    expect(asked, [_id(1), _id(2)]);
    expect(rests, 2);
    expect(store.songs.map((s) => s['ytid']), [_id(3)]);
  });

  test('how long the pause still lasts', () {
    var now = DateTime(2026, 12, 28, 23);
    BreezeYoutubeCalm.reset();
    addTearDown(BreezeYoutubeCalm.reset);
    BreezeYoutubeCalm.clock = () => now;
    expect(BreezeYoutubeCalm.left, Duration.zero);
    BreezeYoutubeCalm.refused();
    now = now.add(const Duration(minutes: 2));
    expect(BreezeYoutubeCalm.left, const Duration(minutes: 3));
    now = now.add(const Duration(minutes: 9));
    expect(BreezeYoutubeCalm.left, Duration.zero);
  });
}
