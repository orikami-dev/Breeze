/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

/// Breeze 3.3 (Orikami, 2026-12-26: « faire un lien atoll, breeze et cirrus
/// », « la partie clip de breeze viendrait de cirrus »): on a TV, Breeze and
/// Cirrus, Orikami's video app, open each other.
///
/// * [BreezeTvClips]: the player's « Clip » button. The song's video is
///   looked for only then, Breeze pauses, Cirrus plays it from the same
///   moment, and the song goes on where it stopped once Breeze is back.
///   While YouTube refuses Breeze, the song's own video opens instead.
/// * Breeze 3.4.1 (Orikami, 2026-12-27): [BreezeTvClips.handOver], the queue
///   goes on in Cirrus while YouTube refuses Breeze: a refused song opens
///   there by itself, and at its end the next one is asked for here first.
/// * [breezeTvPlayLink]: « Écouter dans Breeze » in Cirrus sends the video's
///   YouTube link here: the song plays and the player opens.
///
/// Phones never come here.
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/ongaku/l10n/tv_player_strings.dart';
import 'package:musify/ongaku/lecteur/ondea_toast.dart';
import 'package:musify/ongaku/lecteur/stream_resolve.dart'
    show ResolveFailureKind, classifyResolveError;
import 'package:musify/ongaku/lecteur/youtube_calm.dart';
import 'package:musify/ongaku/reprise/resume_binding.dart';
import 'package:musify/ongaku/theme/ongaku_palettes.dart' show ondeaBehindClip;
import 'package:musify/ongaku/tv/tv_capabilities.dart';
import 'package:musify/ongaku/tv/tv_mode.dart';
import 'package:musify/ongaku/tv/tv_player.dart';
import 'package:musify/ongaku/video/clip_match.dart';
import 'package:musify/ongaku/video/clip_resolver.dart';
import 'package:musify/ongaku/video/clip_streams.dart' show clipVideoIdOf;
import 'package:musify/services/common_services.dart' show getSongDetails;
import 'package:musify/services/router_service.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;
import 'package:musify/utilities/formatter.dart' show getSongId;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// What came of a press on « Clip ».
enum BreezeClipAnswer {
  opened,

  /// The song has no video.
  none,

  /// Not looked for: YouTube refuses the requests ([BreezeYoutubeCalm]), and
  /// the song has no video of its own.
  limited,

  /// No network, or Cirrus did not open.
  failed,

  /// The song changed, or Breeze was left, while it was looked for.
  dropped,
}

/// Opens the songs' videos in Cirrus.
class BreezeTvClips {
  BreezeTvClips._();

  static final instance = BreezeTvClips._();

  static const _channel = MethodChannel('ongaku_android/tv');

  /// The song goes on by itself when Breeze is back within this time. Later,
  /// it stays paused: nobody expects music any more.
  static const keptFor = Duration(minutes: 20);

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// A video is being looked for.
  final searching = ValueNotifier<bool>(false);

  /// Back from Cirrus this long before a song's end, or this long after it
  /// (Cirrus opens, loads and closes): the song was heard to the end.
  static const _early = Duration(seconds: 5);
  static const _late = Duration(seconds: 30);

  String? _song;
  DateTime? _since;

  /// What was left of a song handed over to Cirrus; null for a clip, or when
  /// the song's length is not known.
  Duration? _left;

  /// The song goes on here if Breeze is back before its end.
  bool _resume = true;
  bool _hidden = false;
  StreamSubscription<bool>? _playing;
  AppLifecycleListener? _life;

  /// The video of [item], the song playing, in Cirrus.
  Future<BreezeClipAnswer> open(MediaItem item) async {
    if (searching.value) return BreezeClipAnswer.dropped;
    final key = clipSongKey(item);
    final song = clipSongOf(item);
    if (key == null || song == null) return BreezeClipAnswer.none;
    final limited = BreezeYoutubeCalm.on;
    ClipMatch? match;
    searching.value = true;
    try {
      match = await OndeaClipResolver.instance.resolve(
        key,
        song,
        maySearch: !limited && !offlineMode.value,
        anyCut: true,
      );
    } finally {
      searching.value = false;
    }
    final transport = BreezeTvTransport.instance;
    if (clipSongKey(transport.item) != key || !_inFront) {
      return BreezeClipAnswer.dropped;
    }
    if (match == null) {
      final refused = limited || BreezeYoutubeCalm.on;
      // Breeze 3.4.1: YouTube refuses Breeze (its connection taken for a
      // robot's, on a TV with IPv4 only) while Cirrus still plays: no
      // search, the song itself opens there.
      final own = song.ownVideoId;
      if (!refused) return BreezeClipAnswer.failed;
      if (own == null || offlineMode.value) return BreezeClipAnswer.limited;
      return await _give(item, own)
          ? BreezeClipAnswer.opened
          : BreezeClipAnswer.failed;
    }
    if (!match.found) return BreezeClipAnswer.none;
    final at = match.inStep
        ? match.timeline.videoAt(transport.position.position)
        : Duration.zero;
    final wasPlaying = transport.playing;
    if (wasPlaying) await transport.pause();
    ondeaBehindClip = true;
    if (!await _show(match.videoId!, at)) {
      ondeaBehindClip = false;
      if (wasPlaying) unawaited(transport.play());
      return BreezeClipAnswer.failed;
    }
    if (wasPlaying) _waitFor(key);
    return BreezeClipAnswer.opened;
  }

  /// Whether [handOver] would open [songId]: a TV with Cirrus, Breeze on
  /// screen, and the song somebody asked to play.
  bool takes(String songId) {
    if (!BreezeTv.active.value || !BreezeTvCapabilities.clips.value) {
      return false;
    }
    final transport = BreezeTvTransport.instance;
    return !offlineMode.value &&
        !searching.value &&
        _inFront &&
        transport.asked &&
        clipVideoIdOf(transport.item) == songId;
  }

  /// YouTube refused the song that was to start: Cirrus plays it. False when
  /// it cannot (a phone, no Cirrus, another app on screen, a song of another
  /// source, or one that nobody asked to play).
  Future<bool> handOver() async {
    final item = BreezeTvTransport.instance.item;
    final video = clipVideoIdOf(item);
    if (item == null || video == null || !takes(video)) return false;
    return _give(item, video);
  }

  /// Opens [video], [item] itself, where it stopped; the queue goes on at
  /// its end. Back before it, [item] goes on here only if it was playing.
  Future<bool> _give(MediaItem item, String video) async {
    final transport = BreezeTvTransport.instance;
    final at = transport.holdsSong
        ? transport.position.position
        : Duration.zero;
    final wasPlaying = transport.playing;
    if (wasPlaying) await transport.pause();
    ondeaBehindClip = true;
    if (!await _show(video, at)) {
      ondeaBehindClip = false;
      if (wasPlaying) unawaited(transport.play());
      return false;
    }
    final length = item.duration;
    _waitFor(
      clipSongKey(item)!,
      left: length == null || length <= at ? null : length - at,
      resume: wasPlaying,
    );
    return true;
  }

  static bool get _inFront {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  Future<bool> _show(String videoId, Duration at) async {
    try {
      return await _channel.invokeMethod<bool>('openClip', {
            'videoId': videoId,
            'seconds': at.inSeconds,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      logger.log('Breeze TV: clip not opened', error: e);
      return false;
    }
  }

  /// The song [key] goes on when Breeze is back (with [resume]); the next one
  /// if it was handed over with [left] to play, and heard.
  void _waitFor(String key, {Duration? left, bool resume = true}) {
    forget();
    _song = key;
    _left = left;
    _resume = resume;
    _since = clock();
    _life ??= AppLifecycleListener(
      onHide: () => _hidden = true,
      onResume: _back,
    );
    // Played from elsewhere meanwhile (the TV's home, the remote): what
    // happens then is no longer about the clip.
    _playing = BreezeTvTransport.instance.playingChanges
        .skipWhile((playing) => playing)
        .where((playing) => playing)
        .listen((_) => forget());
  }

  /// Nothing goes on by itself any more.
  void forget() {
    _song = null;
    _since = null;
    _left = null;
    _hidden = false;
    unawaited(_playing?.cancel());
    _playing = null;
  }

  void _back() {
    final song = _song;
    final since = _since;
    final left = _left;
    if (song == null || since == null || !_hidden) return;
    forget();
    final transport = BreezeTvTransport.instance;
    final away = clock().difference(since);
    if (transport.playing || clipSongKey(transport.item) != song) return;
    if (left != null && away >= left - _early && away <= left + _late) {
      // Breeze asks YouTube for the next song first, unless it was refused
      // less than five minutes ago (BreezeYoutubeCalm).
      if (transport.hasNext) unawaited(transport.next());
      return;
    }
    if (!_resume) return;
    if (away > keptFor) return;
    unawaited(transport.play());
  }
}

final _youtubeLink = RegExp(r'(youtube\.com|youtu\.be)/');

/// Looks a video up as a song (tests give their own).
@visibleForTesting
Future<Map<String, dynamic>> Function(String id) breezeTvSongOf = (id) =>
    getSongDetails(0, id);

int _link = 0;

/// Plays the song of the YouTube link [value] and opens the player. A link
/// that comes meanwhile replaces it; anything else is ignored.
Future<void> breezeTvPlayLink(String? value) async {
  final text = value?.trim() ?? '';
  if (!_youtubeLink.hasMatch(text)) return;
  final id = getSongId(text);
  if (id == null) return;
  final link = ++_link;
  // Sent from Cirrus after a clip: that song does not come back.
  BreezeTvClips.instance.forget();
  try {
    final song = await breezeTvSongOf(id);
    // The last session is put back first, or it would replace this song.
    await OndeaResume.controller?.ready.catchError((Object _) {});
    await _untilInFront();
    if (link != _link) return;
    await BreezeTvTransport.instance.playSong(song);
  } catch (e, stackTrace) {
    logger.log('Breeze TV: link not played', error: e, stackTrace: stackTrace);
    final overlay = NavigationManager.parentNavigatorKey.currentState?.overlay;
    if (link != _link || overlay == null) return;
    final strings = TvPlayerStrings.of(overlay.context);
    // YouTube's check page in place of the song's: the limit, not the song.
    final limited =
        BreezeYoutubeCalm.on ||
        classifyResolveError(e) == ResolveFailureKind.blocked;
    showOndeaBanner(
      overlay,
      limited ? strings.clipLimited : strings.linkFailed,
    );
  }
}

/// The link that opened the app, if one did: once.
Future<void> breezeTvPlayOpeningLink() async {
  try {
    await breezeTvPlayLink(await ReceiveSharingIntent.takeOpeningLink());
  } on MissingPluginException {
    // Tests, another platform.
  } on PlatformException catch (e) {
    logger.log('Breeze TV: opening link unknown', error: e);
  }
}

/// Waits for the app to be on screen (the player opens only then), a few
/// seconds at most.
Future<void> _untilInFront() async {
  if (BreezeTvClips._inFront) return;
  final shown = Completer<void>();
  final listener = AppLifecycleListener(
    onResume: () {
      if (!shown.isCompleted) shown.complete();
    },
  );
  await shown.future.timeout(const Duration(seconds: 5), onTimeout: () {});
  listener.dispose();
}
