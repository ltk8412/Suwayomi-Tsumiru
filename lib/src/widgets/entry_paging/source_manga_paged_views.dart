// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../constants/app_sizes.dart';
import '../../features/browse_center/presentation/source_manga_list/controller/source_manga_controller.dart';
import '../../features/manga_book/domain/manga/manga_model.dart';
import '../../features/settings/presentation/appearance/widgets/grid_cover_width_slider/grid_cover_width_slider.dart';
import '../../routes/router_config.dart';
import '../../utils/extensions/custom_extensions.dart';
import '../../utils/webui_meta/webui_settings.dart';
import '../../widgets/custom_circular_progress_indicator.dart';
import '../../widgets/desktop/desktop_page_frame.dart';
import '../../widgets/emoticons.dart';
import '../../widgets/inline_retry_row.dart';
import '../../widgets/manga_cover/list/manga_cover_list_tile.dart';
import 'entry_pagination.dart';
import 'paginated_entries.dart';

/// Tsumiru's paginated Browse grid: display pages are windows over the
/// buffered server pages, with fetch-ahead when the last buffered page is
/// reached. Selected by `entryPagingStyleProvider` ==
/// `EntryPagingStyle.tsumiruPages`.
///
/// The surface owns the controller and the tile factory; this widget owns the
/// windowing and the pager bar.
class SourceMangaPagedGridView extends ConsumerWidget {
  const SourceMangaPagedGridView({
    super.key,
    required this.controller,
    required this.sourceId,
    required this.buildTile,
    this.bottomBar,
  });

  final PagingController<int, MangaDto> controller;
  final String sourceId;

  /// Builds one grid tile; the surface shares it with its other layouts.
  final Widget Function(BuildContext context, MangaDto item) buildTile;

  /// Selection bar overlaid at the bottom of the entries area, exactly where
  /// the surface placed it before the merge (it covers the pager bar while a
  /// selection is active).
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gridMinWidth =
        ref.watch(gridMinWidthProvider) ?? defaultGridCoverMinWidth(context);
    final view = PagingListener(
      controller: controller,
      builder: (context, state, fetchNextPage) {
        // Filter per page exactly like the old grid did so hidden library
        // entries never count toward the display window.
        final hideLibraryEntries = ref.watch(
          webUiBoolProvider('hideLibraryEntries'),
        );
        final items = [
          for (final page in state.pages ?? const <List<MangaDto>>[])
            ...visibleSourceMangas(page, hideLibraryEntries: hideLibraryEntries),
        ];
        final error = state.error;
        if (items.isEmpty) {
          if (error != null) {
            return Emoticons(
              title: error.toString(),
              button: TextButton(
                onPressed: () => controller.refresh(),
                child: Text(context.l10n.retry),
              ),
            );
          }
          // Nothing fetched yet (first page still loading or just reset).
          if (state.pages == null) {
            return const CenterTsumiruShimmerIndicator();
          }
          return Emoticons(
            title: context.l10n.noMangaFound,
            button: TextButton(
              onPressed: () => controller.refresh(),
              child: Text(context.l10n.refresh),
            ),
          );
        }
        // The server page size is fixed; display pages are windows over the
        // buffered entries sized to fit this surface.
        return LayoutBuilder(
          builder: (context, constraints) {
            final layout = coverGridPageLayout(
              width: constraints.maxWidth,
              coverMinWidth: gridMinWidth,
              fixedColumns: 0,
              titleExtent: 0,
              crossAxisSpacing: 2.0,
            );
            return PaginatedEntries(
              pageKey: 'browse-$sourceId',
              blocks: [(start: 0, count: items.length, headerExtent: 0.0)],
              columns: layout.columns,
              rowExtent: layout.rowExtent,
              rowSpacing: 2.0,
              hasNextPage: state.hasNextPage,
              onLoadMore: fetchNextPage,
              pageBuilder: (context, start, end) {
                final grid = CustomScrollView(
                  slivers: [
                    SliverGrid(
                      gridDelegate: mangaCoverGridDelegate(gridMinWidth),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            buildTile(context, items[start + index]),
                        childCount: end - start,
                      ),
                    ),
                  ],
                );
                // Overlays sit at the bottom of the page area, directly above
                // the pager bar, without disturbing the window layout.
                final pageError = state.error;
                final filling = state.isLoading;
                if (pageError == null && !filling) return grid;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    grid,
                    if (pageError != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: InlineRetryRow(
                          message: pageError.toString(),
                          onRetry: fetchNextPage,
                        ),
                      ),
                    if (filling)
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Center(child: MiniCircularProgressIndicator()),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
    final body = DesktopBoxBleed(start: kMangaCoverCardInset / 2, child: view);
    final bar = bottomBar;
    if (bar == null) return body;
    return Stack(
      children: [
        body,
        Positioned(left: 0, right: 0, bottom: 0, child: bar),
      ],
    );
  }
}

/// Nominal rendered height of [MangaCoverListTile] at scale 1.0, derived the
/// same way as `kCompactTileExtent` in `app_sizes.dart`: the compact 60 px
/// cover at 2:3 (no card inset) plus the tile's `KEdgeInsets.a8` padding on
/// both vertical edges (`kListTilePadding * 2`).
final kSourceMangaListTileExtent =
    mangaCoverBoxHeight(kCompactCoverWidth, coverInset: 0) +
        kListTilePadding * 2;

/// Tsumiru's paginated Browse list: the list counterpart of
/// [SourceMangaPagedGridView] over the same buffered server pages.
class SourceMangaPagedListView extends ConsumerWidget {
  const SourceMangaPagedListView({
    super.key,
    required this.controller,
    required this.sourceId,
    required this.selectedIds,
    required this.selecting,
    required this.onToggleSelection,
    this.bottomBar,
  });

  final PagingController<int, MangaDto> controller;
  final String sourceId;
  final Set<int> selectedIds;
  final bool selecting;
  final void Function(int mangaId) onToggleSelection;

  /// Selection bar overlaid at the bottom of the entries area (see
  /// [SourceMangaPagedGridView.bottomBar]).
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = PagingListener(
      controller: controller,
      builder: (context, state, fetchNextPage) {
        // Filter per page exactly like the old list did so hidden library
        // entries never count toward the display window.
        final hideLibraryEntries = ref.watch(
          webUiBoolProvider('hideLibraryEntries'),
        );
        final items = [
          for (final page in state.pages ?? const <List<MangaDto>>[])
            ...visibleSourceMangas(page, hideLibraryEntries: hideLibraryEntries),
        ];
        final error = state.error;
        if (items.isEmpty) {
          if (error != null) {
            return Emoticons(
              title: error.toString(),
              button: TextButton(
                onPressed: () => controller.refresh(),
                child: Text(context.l10n.retry),
              ),
            );
          }
          // Nothing fetched yet (first page still loading or just reset).
          if (state.pages == null) {
            return const CenterTsumiruShimmerIndicator();
          }
          return Emoticons(
            title: context.l10n.noMangaFound,
            button: TextButton(
              onPressed: () => controller.refresh(),
              child: Text(context.l10n.refresh),
            ),
          );
        }
        // The server page size is fixed; display pages are windows over the
        // buffered entries sized to fit this surface.
        return PaginatedEntries(
          pageKey: 'browse-$sourceId',
          blocks: [(start: 0, count: items.length, headerExtent: 0.0)],
          columns: 1,
          rowExtent: kSourceMangaListTileExtent,
          rowSpacing: 0,
          hasNextPage: state.hasNextPage,
          onLoadMore: fetchNextPage,
          pageBuilder: (context, start, end) {
            final list = CustomScrollView(
              slivers: [
                SliverFixedExtentList(
                  itemExtent: kSourceMangaListTileExtent,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = items[start + index];
                      return MangaCoverListTile(
                        manga: item,
                        selected: selectedIds.contains(item.id),
                        linkLocation: MangaRoute(mangaId: item.id).location,
                        onLongPress: () => onToggleSelection(item.id),
                        onPressed: () => selecting
                            ? onToggleSelection(item.id)
                            : MangaRoute(mangaId: item.id).push(context),
                      );
                    },
                    childCount: end - start,
                  ),
                ),
              ],
            );
            // Overlays sit at the bottom of the page area, directly above
            // the pager bar, without disturbing the window layout.
            final pageError = state.error;
            final filling = state.isLoading;
            if (pageError == null && !filling) return list;
            return Stack(
              fit: StackFit.expand,
              children: [
                list,
                if (pageError != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: InlineRetryRow(
                      message: pageError.toString(),
                      onRetry: fetchNextPage,
                    ),
                  ),
                if (filling)
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Center(child: MiniCircularProgressIndicator()),
                  ),
              ],
            );
          },
        );
      },
    );
    final body = DesktopBoxBleed(start: kListTilePadding, child: view);
    final bar = bottomBar;
    if (bar == null) return body;
    return Stack(
      children: [
        body,
        Positioned(left: 0, right: 0, bottom: 0, child: bar),
      ],
    );
  }
}
