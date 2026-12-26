/*
 *     Breeze — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/extensions/l10n.dart';
import 'package:musify/ongaku/l10n/decouverte_strings.dart';
import 'package:musify/ongaku/l10n/ensemble_strings.dart';
import 'package:musify/ongaku/l10n/ongaku_strings.dart';
import 'package:musify/ongaku/l10n/podcast_strings.dart';
import 'package:musify/ongaku/l10n/serveurs_strings.dart';
import 'package:musify/ongaku/l10n/tv_strings.dart';
import 'package:musify/ongaku/screens/ongaku_library_page.dart'
    show
        OngakuLibraryCategory,
        ongakuHiddenLibraryCategories,
        ongakuLibraryOrder,
        ongakuOrderedCategories;
import 'package:musify/ongaku/serveurs/server_store.dart';
import 'package:musify/ongaku/tv/tv_collections.dart';
import 'package:musify/ongaku/tv/tv_grid.dart';
import 'package:musify/ongaku/tv/tv_strip.dart';
import 'package:musify/ongaku/tv/tv_tiles.dart' show BreezeTvTile;
import 'package:musify/services/settings_manager.dart' show offlineMode;

/// Breeze 3.4 (Orikami, 2026-12-27): Bibliothèque on a TV, a strip
/// (tv_strip.dart): Playlists, Artistes, Albums, Titres, Favoris…, in the
/// order and with the choices made on the phone, each with its content right
/// under it, then what was added lately and « Autres », the collections that
/// have a page of their own (podcasts, servers, Mode voyage, Ensemble).
class BreezeTvLibraryPage extends StatelessWidget {
  const BreezeTvLibraryPage({super.key});

  /// What a collection shows under the strip; the others are in « Autres ».
  static WidgetBuilder? _content(String id) => switch (id) {
    'playlists' ||
    'artists' ||
    'albums' => (_) => BreezeTvLibraryGridPage(kind: id),
    'songs' => (_) => const BreezeTvAllSongsPage(),
    'liked' => (_) => const BreezeTvUserSongsPage(page: 'liked'),
    'downloaded' => (_) => const BreezeTvUserSongsPage(page: 'offline'),
    'recents' => (_) => const BreezeTvUserSongsPage(page: 'recents'),
    'localFiles' => (_) => const BreezeTvLocalFilesPage(),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        offlineMode,
        ongakuHiddenLibraryCategories,
        ongakuLibraryOrder,
        ServerStore.instance.servers,
      ]),
      builder: (context, _) {
        final offline = offlineMode.value;
        final tv = TvStrings.of(context);
        final hidden = ongakuHiddenLibraryCategories.value;
        final categories = ongakuOrderedCategories(ongakuLibraryOrder.value)
            .where((c) => !c.online || !offline)
            .where((c) => c.id != 'servers' || ServerStore.instance.hasServers)
            .where((c) => !hidden.contains(c.id))
            // The galaxy is made for fingers; the rail has the radios.
            .where((c) => c.id != 'galaxy' && c.id != 'radio');
        final others = <OngakuLibraryCategory>[];
        final entries = <BreezeTvStripEntry>[];
        for (final category in categories) {
          final content = _content(category.id);
          if (content == null) {
            others.add(category);
          } else {
            entries.add(
              BreezeTvStripEntry(
                id: category.id,
                icon: category.icon,
                label: breezeTvCategoryLabel(context, category.id),
                builder: content,
              ),
            );
          }
        }
        return BreezeTvStripPage(
          key: const ValueKey('breeze-tv-library'),
          entries: [
            ...entries,
            if (!offline)
              BreezeTvStripEntry(
                id: 'added',
                icon: Icons.schedule_rounded,
                label: tv.recentlyAdded,
                builder: (_) => const BreezeTvLibraryGridPage(kind: 'added'),
              ),
            // Never an empty strip, whatever was hidden on the phone.
            if (others.isNotEmpty || (offline && entries.isEmpty))
              BreezeTvStripEntry(
                id: 'others',
                icon: Icons.apps_rounded,
                label: tv.others,
                builder: (context) => BreezeTvGridView(
                  title: tv.others,
                  sections: [breezeTvTileSection(_tiles(context, others))],
                  message: others.isEmpty ? tv.noSongs : null,
                ),
              ),
          ],
        );
      },
    );
  }

  /// A hue walk from the theme's colour, one step per tile.
  static List<BreezeTvTile> _tiles(
    BuildContext context,
    List<OngakuLibraryCategory> categories,
  ) {
    final hsl = HSLColor.fromColor(Theme.of(context).colorScheme.primary);
    return [
      for (final (index, category) in categories.indexed)
        (
          title: breezeTvCategoryLabel(context, category.id),
          icon: category.icon,
          colors: [
            hsl
                .withHue((hsl.hue + index * 26) % 360)
                .withLightness(0.55)
                .toColor(),
            hsl
                .withHue((hsl.hue + index * 26 + 30) % 360)
                .withLightness(0.32)
                .toColor(),
          ],
          open: () => context.push(category.path),
        ),
    ];
  }
}

/// The name of a Library collection (the phone's rows say the same).
String breezeTvCategoryLabel(BuildContext context, String id) {
  final l10n = context.l10n!;
  final strings = OngakuStrings.of(context);
  return switch (id) {
    'playlists' => l10n.playlists,
    'artists' => l10n.artists,
    'albums' => l10n.albums,
    'songs' => strings.libSongs,
    'liked' => strings.libLiked,
    'downloaded' => strings.libDownloaded,
    'localFiles' => strings.localFiles,
    'recents' => strings.recentlyPlayed,
    'podcasts' => PodcastStrings.of(context).podcasts,
    'servers' => ServeursStrings.of(context).servers,
    'travel' => DecouverteStrings.of(context).travel,
    'ensemble' => EnsembleStrings.of(context).title,
    _ => strings.libRadio,
  };
}
