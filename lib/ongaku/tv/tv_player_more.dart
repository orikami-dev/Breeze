/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

/// Breeze 3.4 (Orikami, 2026-12-27: elements of Cirrus in Breeze): « Plus »
/// in the player on a TV: a glass list with, on each line, an icon and the
/// current value; a line with choices opens them in place, Back comes back
/// to the list, then closes it. Sleep timer, speed, shuffle, repeat, a
/// playlist to add the song to, its mix, its artist and its album.
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/harmonie/glass_sheet.dart';
import 'package:musify/ongaku/l10n/lecteur_strings.dart';
import 'package:musify/ongaku/l10n/lecture_strings.dart';
import 'package:musify/ongaku/l10n/mix_strings.dart';
import 'package:musify/ongaku/l10n/ongaku_strings.dart';
import 'package:musify/ongaku/l10n/tv_player_strings.dart';
import 'package:musify/ongaku/lecteur/ondea_toast.dart';
import 'package:musify/ongaku/lecteur/player_controls.dart'
    show ondeaOpenAlbumWithBanner;
import 'package:musify/ongaku/lecteur/sleep_clock.dart';
import 'package:musify/ongaku/lecteur/smart_sleep.dart';
import 'package:musify/ongaku/mix/song_mix_actions.dart';
import 'package:musify/ongaku/navigation/ondea_links.dart';
import 'package:musify/ongaku/theme/ongaku_motion.dart';
import 'package:musify/ongaku/tv/tv_motion.dart';
import 'package:musify/ongaku/tv/tv_player.dart' show BreezeTvTransport;
import 'package:musify/ongaku/tv/tv_widgets.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/services/settings_manager.dart'
    show repeatNotifier, shuffleNotifier;
import 'package:musify/utilities/mediaitem.dart';

/// Opens « Plus » for [item], the song playing.
Future<void> showBreezeTvPlayerMore(
  BuildContext context,
  MediaItem item,
) async {
  final chosen = await showOndeaGlassSheet<VoidCallback>(
    context,
    width: 400,
    handle: false,
    padding: const EdgeInsets.all(16),
    builder: (_) => BreezeTvPlayerMore(player: context, item: item),
  );
  // What leaves the player runs once the list has closed.
  if (chosen != null && context.mounted) chosen();
}

enum _Page { root, timer, speed, playlists, artists }

class BreezeTvPlayerMore extends StatefulWidget {
  const BreezeTvPlayerMore({
    super.key,
    required this.player,
    required this.item,
  });

  /// The player's context: pages open from it, banners over it.
  final BuildContext player;
  final MediaItem item;

  @override
  State<BreezeTvPlayerMore> createState() => _BreezeTvPlayerMoreState();
}

class _BreezeTvPlayerMoreState extends State<BreezeTvPlayerMore> {
  static const _minutes = [15, 30, 45, 60];
  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  final _nodes = <String, FocusNode>{};
  _Page _page = _Page.root;

  /// The time left moves while the list is open.
  Timer? _ticker;

  MediaItem get _item => widget.item;
  bool get _isRadio => _item.extras?['isLive'] == true;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && OndeaSleepClock.state.value is SleepAt) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _node(String id) =>
      _nodes[id] ??= FocusNode(debugLabel: 'Breeze TV more $id');

  /// Shows [page], the remote on its line [start].
  void _open(_Page page, String start) {
    setState(() => _page = page);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _node(start).requestFocus();
    });
  }

  /// Back in the list, on the line whose choices were open.
  void _home() => _open(_Page.root, _page.name);

  void _leave(VoidCallback then) => Navigator.of(context).pop(then);

  void _banner(String text) =>
      showOndeaBanner(Overlay.of(widget.player, rootOverlay: true), text);

  // ------------------------------------------------------------ values

  String _timerValue(LecteurStrings strings, TvPlayerStrings tv) =>
      switch (OndeaSleepClock.state.value) {
        SleepOff() => strings.off,
        SleepAt(:final endsAt) => OndeaSleepPlan.shortLeft(
          endsAt.difference(DateTime.now()),
        ),
        SleepAtEndOfSong() => tv.endOfSong,
        SleepAtEndOfQueue() => tv.endOfList,
      };

  BreezeTvTransport get _transport => BreezeTvTransport.instance;

  bool _isSpeed(double speed) => (_transport.speed - speed).abs() < 0.02;

  String _speedLabel(LecteurStrings strings, double speed) =>
      (speed - 1).abs() < 0.02 ? strings.normal : strings.speedValue(speed);

  /// Off, the whole list, this song (as the phone's button).
  void _repeat(AudioServiceRepeatMode mode) {
    final alone = _transport.queueLength <= 1;
    final next = switch (mode) {
      AudioServiceRepeatMode.none =>
        alone ? AudioServiceRepeatMode.one : AudioServiceRepeatMode.all,
      AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
      _ => AudioServiceRepeatMode.none,
    };
    unawaited(_transport.setRepeat(next));
  }

  void _addTo(String playlistId) {
    final message = addSongInCustomPlaylist(
      widget.player,
      playlistId,
      mediaItemToMap(_item),
    );
    Navigator.of(context).pop();
    _banner(message);
  }

  /// A new playlist without a keyboard: it can be renamed later.
  void _addToNew(String name) {
    final titles = {
      for (final playlist in _playlists) playlist['title']?.toString(),
    };
    var title = name;
    for (var i = 2; titles.contains(title); i++) {
      title = '$name $i';
    }
    final (_, id) = createCustomPlaylist(title, null, widget.player);
    _addTo(id);
  }

  /// One's own playlists, those in folders included.
  List<Map> get _playlists => getUserCustomPlaylists();

  // ------------------------------------------------------------- pages

  List<Widget> _root(LecteurStrings strings, TvPlayerStrings tv) {
    final song = mediaItemToMap(_item);
    final links = ondeaCanOpenLinks(_item);
    final artists = ondeaArtistNames(_item.artist ?? '');
    return [
      _line(
        'timer',
        icon: Icons.bedtime_rounded,
        label: strings.sleepTimer,
        value: _timerValue(strings, tv),
        opens: true,
        first: true,
        onTap: () => _open(
          _Page.timer,
          OndeaSleepClock.state.value is SleepOff ? '15' : 'timer-off',
        ),
      ),
      if (!_isRadio) ...[
        _line(
          'speed',
          icon: Icons.speed_rounded,
          label: strings.speed,
          value: _speedLabel(strings, _transport.speed),
          opens: true,
          onTap: () => _open(
            _Page.speed,
            'x${_speeds.firstWhere(_isSpeed, orElse: () => 1)}',
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: shuffleNotifier,
          builder: (context, on, _) => _line(
            'shuffle',
            icon: Icons.shuffle_rounded,
            label: tv.shuffle,
            value: on ? strings.on : strings.off,
            onTap: () => unawaited(_transport.setShuffle(!on)),
          ),
        ),
        ValueListenableBuilder<AudioServiceRepeatMode>(
          valueListenable: repeatNotifier,
          builder: (context, mode, _) => _line(
            'repeat',
            icon: mode == AudioServiceRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            label: strings.repeat,
            value: switch (mode) {
              AudioServiceRepeatMode.none => strings.off,
              AudioServiceRepeatMode.one => tv.repeatThis,
              _ => tv.repeatAll,
            },
            onTap: () => _repeat(mode),
          ),
        ),
        _line(
          'playlists',
          icon: Icons.playlist_add_rounded,
          label: strings.addToPlaylist,
          opens: true,
          onTap: () =>
              _open(_Page.playlists, _playlists.isEmpty ? 'new' : 'playlist-0'),
        ),
        if (links && ondeaCanMakeMix(song))
          _line(
            'mix',
            icon: Icons.auto_awesome_rounded,
            label: MixStrings.of(context).createMix,
            onTap: () => _leave(() => ondeaOpenSongMix(widget.player, song)),
          ),
        if (links) ...[
          _line(
            'artists',
            icon: Icons.person_rounded,
            label: strings.goToArtist,
            value: artists.length == 1 ? artists.single : null,
            opens: artists.length > 1,
            onTap: () => artists.length > 1
                ? _open(_Page.artists, 'artist-0')
                : _leave(
                    () => ondeaOpenArtist(widget.player, _item, artists.single),
                  ),
          ),
          _line(
            'album',
            icon: Icons.album_rounded,
            label: strings.goToAlbum,
            onTap: () =>
                _leave(() => ondeaOpenAlbumWithBanner(widget.player, _item)),
          ),
        ],
      ],
    ];
  }

  List<Widget> _timer(TvPlayerStrings tv) {
    final state = OndeaSleepClock.state.value;
    void set(VoidCallback timer) {
      timer();
      _home();
    }

    return [
      if (state is! SleepOff)
        _line(
          'timer-off',
          icon: Icons.bedtime_off_rounded,
          label: tv.timerOff,
          onTap: () => set(OndeaSmartSleep.cancel),
        ),
      if (state is SleepAt)
        _line(
          'timer-more',
          icon: Icons.more_time_rounded,
          label: LectureStrings.of(context).sleepExtended,
          value: OndeaSleepPlan.shortLeft(
            state.endsAt.difference(DateTime.now()),
          ),
          onTap: () => setState(OndeaSmartSleep.addFiveMinutes),
        ),
      for (final minutes in _minutes)
        _line(
          '$minutes',
          icon: Icons.timer_outlined,
          label: OngakuStrings.of(context).minShort(minutes),
          onTap: () =>
              set(() => OndeaSmartSleep.setTimer(Duration(minutes: minutes))),
        ),
      _line(
        'timer-song',
        icon: Icons.music_note_rounded,
        label: tv.endOfSong,
        chosen: state is SleepAtEndOfSong,
        onTap: () => set(OndeaSmartSleep.endOfSong),
      ),
      if (!_isRadio)
        _line(
          'timer-list',
          icon: Icons.queue_music_rounded,
          label: tv.endOfList,
          chosen: state is SleepAtEndOfQueue,
          onTap: () => set(OndeaSmartSleep.endOfList),
        ),
    ];
  }

  List<Widget> _speedPage(LecteurStrings strings) => [
    for (final speed in _speeds)
      _line(
        'x$speed',
        icon: Icons.speed_rounded,
        label: _speedLabel(strings, speed),
        chosen: _isSpeed(speed),
        onTap: () {
          unawaited(_transport.setSpeed(speed));
          _home();
        },
      ),
  ];

  List<Widget> _playlistsPage(TvPlayerStrings tv) => [
    for (final (i, playlist) in _playlists.indexed)
      _line(
        'playlist-$i',
        icon: Icons.queue_music_rounded,
        label: playlist['title']?.toString() ?? '',
        value: '${(playlist['list'] as List?)?.length ?? 0}',
        onTap: () => _addTo(playlist['ytid'].toString()),
      ),
    _line(
      'new',
      icon: Icons.add_rounded,
      label: tv.newPlaylist,
      onTap: () => _addToNew(tv.newPlaylist),
    ),
  ];

  List<Widget> _artistsPage() => [
    for (final (i, name) in ondeaArtistNames(_item.artist ?? '').indexed)
      _line(
        'artist-$i',
        icon: Icons.person_rounded,
        label: name,
        onTap: () => _leave(() => ondeaOpenArtist(widget.player, _item, name)),
      ),
  ];

  Widget _line(
    String id, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    String? value,
    bool opens = false,
    bool chosen = false,
    bool first = false,
  }) => _Line(
    key: ValueKey('breeze-tv-more-$id'),
    focusNode: _node(id),
    autofocus: first,
    icon: icon,
    label: label,
    value: value,
    opens: opens,
    chosen: chosen,
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final strings = LecteurStrings.of(context);
    final tv = TvPlayerStrings.of(context);
    final (title, lines) = switch (_page) {
      _Page.root => (tv.more, _root(strings, tv)),
      _Page.timer => (strings.sleepTimer, _timer(tv)),
      _Page.speed => (strings.speed, _speedPage(strings)),
      _Page.playlists => (strings.addToPlaylist, _playlistsPage(tv)),
      _Page.artists => (tv.artists, _artistsPage()),
    };
    return PopScope(
      canPop: _page == _Page.root,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home();
      },
      child: FocusTraversalGroup(
        child: Column(
          key: const ValueKey('breeze-tv-more'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            for (final (index, line) in lines.indexed) ...[
              if (index > 0) const SizedBox(height: 6),
              line,
            ],
          ],
        ),
      ),
    );
  }
}

/// A line of « Plus »: the look of the TV's action lists, with its value at
/// the end, an arrow when it opens choices, a check on the one chosen.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.focusNode,
    required this.autofocus,
    required this.icon,
    required this.label,
    required this.value,
    required this.opens,
    required this.chosen,
    required this.onTap,
  });

  final FocusNode focusNode;
  final bool autofocus;
  final IconData icon;
  final String label;
  final String? value;
  final bool opens;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final value = this.value;
    TextStyle style(Color color, FontWeight weight, double size) => TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      fontWeight: weight,
      color: color,
    );
    return BreezeTvPressable(
      focusNode: focusNode,
      autofocus: autofocus,
      onTap: onTap,
      semanticLabel: value == null ? label : '$label, $value',
      builder: (context, focused) {
        final ink = focused ? colorScheme.onPrimary : colorScheme.onSurface;
        final soft = ink.withValues(alpha: focused ? 0.85 : 0.6);
        return AnimatedScale(
          scale: focused ? 1.03 : 1,
          duration: BreezeTvMotion.focus,
          curve: OngakuMotion.curve,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: focused
                  ? colorScheme.primary
                  : ink.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: focused
                    ? Colors.white.withValues(alpha: 0.7)
                    : ink.withValues(alpha: 0.12),
                width: focused ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 22, color: ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style(ink, FontWeight.w700, 16),
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style(soft, FontWeight.w600, 15),
                    ),
                  ),
                ],
                if (opens || chosen) ...[
                  const SizedBox(width: 6),
                  Icon(
                    chosen ? Icons.check_rounded : Icons.chevron_right_rounded,
                    size: 20,
                    color: chosen && !focused ? colorScheme.primary : soft,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
