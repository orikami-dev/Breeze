/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/foundation.dart';
import 'package:musify/ongaku/navigation/ondea_cache.dart';

/// Breeze 3.3: YouTube limits the requests of an address that asks too
/// much, for a while. Going on asking keeps the limit on, so what nobody
/// waits for (Accueil's mixes, the songs ahead, the downloads) stops for
/// [rest], and what is left goes to the song asked for now. A song that
/// YouTube serves ends the pause.
///
/// Breeze 3.4.1: refused again after a pause, the next one is twice as long
/// ([longest] at most), and all of it is remembered when the app is closed:
/// a TV asked for everything again at each opening.
abstract final class BreezeYoutubeCalm {
  static const rest = Duration(minutes: 5);
  static const longest = Duration(hours: 1);

  /// A refusal this long after the last pause is a new story.
  static const _forgetAfter = Duration(hours: 1);

  static const _key = 'breeze_youtube_calm';

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static DateTime? _until;
  static Duration _length = rest;
  static int _count = 0;
  static bool _read = false;

  /// YouTube refused a request because there were too many.
  static void refused() {
    _remember();
    final now = clock();
    final until = _until;
    if (until == null || now.difference(until) > _forgetAfter) {
      _length = rest;
      _count = 1;
    } else {
      _count++;
      if (!now.isBefore(until)) {
        final doubled = _length * 2;
        _length = doubled > longest ? longest : doubled;
      }
    }
    _until = now.add(_length);
    OndeaCache.write(_key, {
      'until': _until!.toIso8601String(),
      'minutes': _length.inMinutes,
      'count': _count,
    }).ignore();
  }

  /// YouTube served a song.
  static void served() {
    _remember();
    if (_until == null) return;
    _clear();
    OndeaCache.write(_key, const <String, Object>{}).ignore();
  }

  /// Whether requests nobody waits for are paused.
  static bool get on => left > Duration.zero;

  /// How long the pause still lasts.
  static Duration get left {
    _remember();
    final left = _until?.difference(clock()) ?? Duration.zero;
    return left.isNegative ? Duration.zero : left;
  }

  /// Refused more than once and no song served since: trying the same song
  /// again a moment later brings nothing.
  static bool get lasting {
    _remember();
    final until = _until;
    return _count > 1 &&
        until != null &&
        clock().difference(until) <= _forgetAfter;
  }

  /// What the last opening of the app left, once.
  static void _remember() {
    if (_read || !OndeaCache.ready) return;
    _read = true;
    if (_until != null) return;
    final saved = OndeaCache.read(_key);
    if (saved is! Map) return;
    final until = DateTime.tryParse('${saved['until']}');
    final minutes = saved['minutes'];
    final count = saved['count'];
    if (until == null || minutes is! int || count is! int) return;
    // The clock of the device was moved.
    if (until.difference(clock()) > longest) return;
    _until = until;
    _length = Duration(
      minutes: minutes.clamp(rest.inMinutes, longest.inMinutes),
    );
    _count = count;
  }

  static void _clear() {
    _until = null;
    _length = rest;
    _count = 0;
  }

  /// As when the app is opened again.
  @visibleForTesting
  static void forgetMemory() {
    _clear();
    _read = false;
  }

  /// As on a device where YouTube never refused anything.
  @visibleForTesting
  static void reset() {
    clock = DateTime.now;
    _clear();
    _read = true;
  }
}
