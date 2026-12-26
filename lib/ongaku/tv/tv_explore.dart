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
import 'package:musify/database/playlists.db.dart';
import 'package:musify/ongaku/explore/explore_browse_page.dart';
import 'package:musify/ongaku/explore/explore_client.dart';
import 'package:musify/ongaku/explore/explore_loader.dart';
import 'package:musify/ongaku/explore/explore_models.dart';
import 'package:musify/ongaku/explore/explore_page.dart' show exploreChartPath;
import 'package:musify/ongaku/explore/explore_tiles.dart'
    show gradientForColor, ondeaMoods;
import 'package:musify/ongaku/explore/explore_widgets.dart'
    show ondeaPlaylistPath;
import 'package:musify/ongaku/home/home_shelves.dart';
import 'package:musify/ongaku/l10n/auto_strings.dart';
import 'package:musify/ongaku/l10n/navigation_strings.dart';
import 'package:musify/ongaku/l10n/ongaku_strings.dart';
import 'package:musify/ongaku/l10n/tv_strings.dart';
import 'package:musify/ongaku/navigation/ondea_navigation.dart'
    show ondeaExplorePath;
import 'package:musify/ongaku/tv/tv_actions.dart';
import 'package:musify/ongaku/tv/tv_grid.dart';
import 'package:musify/ongaku/tv/tv_strip.dart';
import 'package:musify/ongaku/tv/tv_tiles.dart';
import 'package:musify/ongaku/widgets/ongaku_page_parts.dart';
import 'package:musify/services/settings_manager.dart' show offlineMode;

/// Breeze 3.4 (Orikami, 2026-12-27): Explorer on a TV, a strip
/// (tv_strip.dart): Nouveautés, Classements, the six moods, Genres and the
/// playlists by theme, each with its content right under it. The same
/// sources as the phone's Explore (cache first, then the network), asked
/// for only once the remote rests on a pill.
class BreezeTvExplorePage extends StatelessWidget {
  const BreezeTvExplorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final language = exploreLanguageOf(context);
    final strings = NavigationStrings.of(context);
    final auto = AutoStrings.forLanguage(
      Localizations.localeOf(context).languageCode,
    );
    final tv = TvStrings.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: offlineMode,
      builder: (context, offline, _) => BreezeTvStripPage(
        key: const ValueKey('breeze-tv-explore'),
        entries: [
          if (!offline)
            BreezeTvStripEntry(
              id: 'releases',
              icon: Icons.new_releases_rounded,
              label: strings.newReleases,
              builder: (_) => BreezeTvBrowsePage(
                page: ExploreBrowsePage.releases(
                  language: language,
                  title: strings.newReleases,
                ),
              ),
            ),
          BreezeTvStripEntry(
            id: 'charts',
            icon: Icons.leaderboard_rounded,
            label: strings.charts,
            builder: _charts,
          ),
          if (!offline) ...[
            for (final mood in ondeaMoods)
              BreezeTvStripEntry(
                id: mood.key,
                icon: mood.icon,
                label: strings.mood(mood.key),
                builder: (_) => BreezeTvBrowsePage(
                  page: ExploreBrowsePage.mood(
                    language: language,
                    mood: mood,
                    title: strings.mood(mood.key),
                    resultsTitle: strings.playlists,
                  ),
                ),
              ),
            BreezeTvStripEntry(
              id: 'genres',
              icon: Icons.library_music_rounded,
              label: auto.genres,
              builder: (context) => _genres(context, language),
            ),
          ],
          BreezeTvStripEntry(
            id: 'playlists',
            icon: Icons.queue_music_rounded,
            label: tv.playlists,
            builder: _playlists,
          ),
        ],
      ),
    );
  }

  static Widget _charts(BuildContext context) {
    final strings = NavigationStrings.of(context);
    const codes = ['FR', 'ZZ', 'US', 'GB', 'BE', 'CA', 'DE', 'JP'];
    return BreezeTvGridView(
      title: strings.charts,
      sections: [
        breezeTvTileSection([
          for (final code in codes)
            (
              title: code == 'ZZ'
                  ? strings.topWorld
                  : strings.topCountry(strings.country(code)),
              icon: Icons.leaderboard_rounded,
              colors: chartColors(code),
              open: () => context.push(exploreChartPath(code)),
            ),
        ]),
      ],
    );
  }

  /// The sixteen genres, then YouTube Music's own list of genres and moods,
  /// once it is there.
  static Widget _genres(BuildContext context, String language) {
    final auto = AutoStrings.forLanguage(
      Localizations.localeOf(context).languageCode,
    );
    Widget view([List<ExploreCategory> categories = const []]) =>
        BreezeTvGridView(
          title: auto.genres,
          sections: [
            breezeTvTileSection(breezeTvGenreTiles(context)),
            if (categories.isNotEmpty)
              breezeTvTileSection([
                for (final (i, category) in categories.indexed)
                  (
                    title: category.title,
                    icon: Icons.music_note_rounded,
                    colors: gradientForColor(category.color, seed: i),
                    open: () => context.push(
                      '$ondeaExplorePath/category/'
                      '${Uri.encodeComponent(category.params)}',
                      extra: category,
                    ),
                  ),
              ], title: TvStrings.of(context).browse),
          ],
        );
    return ExploreLoader<List<ExploreCategory>>(
      cacheKey: ExploreKeys.moods(language),
      read: cachedCategories,
      fetch: () => ondeaExploreSource.moodsAndGenres(language),
      save: saveCategories,
      isEmpty: (categories) => categories.isEmpty,
      loading: (_) => view(),
      failed: (_, _) => view(),
      builder: (_, categories, _) => view(categories),
    );
  }

  /// Musify's playlists, by theme.
  static Widget _playlists(BuildContext context) {
    return BreezeTvGridView(
      title: TvStrings.of(context).playlists,
      sections: [
        for (final theme in const [
          PlaylistTheme.moods,
          PlaylistTheme.charts,
          PlaylistTheme.hipHop,
          PlaylistTheme.party,
          PlaylistTheme.rock,
          PlaylistTheme.world,
        ])
          BreezeTvGridSection(
            title: OngakuStrings.of(context).themeTitle(theme),
            items: [
              for (final playlist in playlistsForTheme(playlistsDB, theme))
                _playlist(context, playlist),
            ],
          ),
      ],
    );
  }

  static BreezeTvGridItem _playlist(BuildContext context, Map playlist) {
    final id = playlist['ytid']?.toString() ?? '';
    final title = playlist['title']?.toString() ?? '';
    final artwork = OngakuCoverImage(playlist['image']?.toString());
    void open() {
      if (id.isNotEmpty) context.push(ondeaPlaylistPath(context, id));
    }

    return BreezeTvGridItem(
      artwork: artwork,
      title: title,
      onTap: open,
      onMenu: (context) => showBreezeTvActions(
        context,
        title: title,
        artwork: artwork,
        actions: breezeTvCollectionActions(context, open: open),
      ),
    );
  }
}
