// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:material_ui/material_ui.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../constants/app_sizes.dart';
import '../../constants/enum.dart';
import '../../features/manga_book/domain/chapter/chapter_model.dart';
import '../../features/manga_book/domain/updates/updates_grouping.dart';
import '../../utils/extensions/custom_extensions.dart';
import '../../widgets/custom_circular_progress_indicator.dart';
import '../../widgets/desktop/desktop_page_frame.dart';
import '../../widgets/emoticons.dart';
import '../../widgets/inline_retry_row.dart';
import 'entry_pagination.dart';
import 'paginated_entries.dart';

/// Rendered height of the updates date heading, charged against the page
/// budget for every heading (including the running heading of a mid-day
/// page).
///
/// Phone: a one-line-title `ListTile` hits its default target tile height of
/// 56 px. Desktop: the same 24 px text line inside the heading's 16+8 px
/// contentPadding, i.e. 48 px. Budgeting the taller phone figure keeps pages
/// inside the viewport on both shells.
const kUpdatesDateHeadingExtent = 56.0;

/// Nominal height of one chapter list row: 8 px vertical padding around the
/// tallest common child — the 56×80 cover.
const _kUpdatesListTileExtent = 96.0;

/// Nominal height of a collapsed grouped tile: the list row plus the head
/// tile's "Show N more" line.
const _kUpdatesGroupedTileExtent = 110.0;

/// Nominal height of an expanded grouped tile: the collapsed row plus two
/// tail rows. Groups with more visible tails run taller; the page surface
/// stays scrollable as the safety valve.
const _kUpdatesExpandedGroupedTileExtent = 214.0;

/// Title-below extent of the updates cover card; mirrors the private constant
/// the merged upstream updates screen keeps for its own layouts.
const _kUpdatesCardSubtitleExtent = 22.0;

/// One grouping snapshot of the buffered updates rows, as resolved by the
/// surface (so both paged layouts group exactly once per page set).
typedef UpdatesPageGrouping = ({
  List<ChapterWithMangaDto> items,
  List<UpdatesGroupedEntry> groups,
  Map<int, int> headIndex,
  Map<int, int> groupFlatIndex,
  Set<int> headerIndices,
  Map<int, UpdatesDaySection> sections,
});

/// Resolves the grouping for a set of buffered pages.
typedef UpdatesGroupingResolver =
    UpdatesPageGrouping Function(List<List<ChapterWithMangaDto>>? pages);

/// Tsumiru's paginated Updates surface: day-grouped display windows (a group
/// never splits across pages) with running date headings, a pager bar and
/// fetch-ahead. Selected by `entryPagingStyleProvider` ==
/// `EntryPagingStyle.tsumiruPages`.
///
/// The surface owns the data (via [controller]) and the row builders; this
/// widget owns the page windows, the swipe flip and the page memory.
class UpdatesPagedView extends StatelessWidget {
  const UpdatesPagedView({
    super.key,
    required this.controller,
    required this.groupingMode,
    required this.displayMode,
    required this.gridWidth,
    required this.fixedColumns,
    required this.lastUpdatedAboveList,
    required this.groupingFor,
    required this.buildItem,
    required this.buildGridCard,
    required this.dateHeading,
    required this.resetList,
    this.topBanner,
    this.bottomBar,
  });

  final PagingController<int, ChapterWithMangaDto> controller;
  final UpdatesGroupingMode groupingMode;
  final UpdatesDisplayMode displayMode;
  final double gridWidth;
  final int fixedColumns;
  final bool lastUpdatedAboveList;
  final UpdatesGroupingResolver groupingFor;

  /// One row without its date heading; the window adds the heading (and the
  /// running heading of a mid-day page) itself.
  final Widget Function(
    BuildContext context,
    PagingState<int, ChapterWithMangaDto> state,
    int flatIndex,
  )
  buildItem;

  final Widget Function(
    BuildContext context,
    UpdatesGroupedEntry group,
    List<ChapterWithMangaDto> items,
  )
  buildGridCard;

  /// The surface's date heading (desktop padding included).
  final Widget Function(BuildContext context, String label, {bool first})
  dateHeading;

  final VoidCallback resetList;

  /// Fixed line above the list (the "last updated" line).
  final Widget? topBanner;

  /// Selection bar pinned below the pager bar.
  final Widget? bottomBar;

  /// One block per day section: blocks split exactly where a display entry's
  /// date heading renders — the same points `groupUpdatesByDay` starts a new
  /// section — so grouped entries never split across pages and each heading
  /// (including the running heading of a mid-day page) is charged against the
  /// page height budget as [kUpdatesDateHeadingExtent].
  static List<EntryBlock> _dayBlocks({
    required List<ChapterWithMangaDto> items,
    required Set<int> headerIndices,
    required List<int> flatIndices,
  }) {
    bool hasHeading(int flat) =>
        headerIndices.contains(flat) &&
        int.tryParse(items[flat].fetchedAt) != null;
    if (flatIndices.isEmpty) return const [];
    final blocks = <EntryBlock>[];
    var start = 0;
    var header = hasHeading(flatIndices[0]) ? kUpdatesDateHeadingExtent : 0.0;
    for (var i = 1; i < flatIndices.length; i++) {
      if (!hasHeading(flatIndices[i])) continue;
      blocks.add((start: start, count: i - start, headerExtent: header));
      start = i;
      header = kUpdatesDateHeadingExtent;
    }
    blocks.add((
      start: start,
      count: flatIndices.length - start,
      headerExtent: header,
    ));
    return blocks;
  }

  /// The block strictly containing [index], or null when [index] sits on a
  /// block boundary. Blocks are contiguous and ascending.
  static EntryBlock? _blockContaining(List<EntryBlock> blocks, int index) {
    for (final block in blocks) {
      if (block.start >= index) return null;
      if (index < block.start + block.count) return block;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final banner = topBanner;
    final bar = bottomBar;
    return RefreshIndicator(
      onRefresh: () async => resetList(),
      child: Column(
        children: [
          if (banner != null) banner,
          Expanded(
            child: PagingListener(
              controller: controller,
              builder: (context, state, fetchNextPage) {
                final grouping = groupingFor(state.pages);
                final items = grouping.items;
                final error = state.error;
                if (items.isEmpty) {
                  if (error != null) {
                    return Emoticons(
                      title: error.toString(),
                      button: TextButton(
                        onPressed: resetList,
                        child: Text(context.l10n.retry),
                      ),
                    );
                  }
                  // Nothing fetched yet (first page still loading or just reset).
                  if (state.pages == null) {
                    return const CenterTsumiruShimmerIndicator();
                  }
                  return Emoticons(
                    title: context.l10n.noUpdatesFound,
                    button: TextButton(
                      onPressed: resetList,
                      child: Text(context.l10n.refresh),
                    ),
                  );
                }

                // The compact shell has no display-mode control and always
                // rendered the chapter list; only the desktop shell honours
                // the setting.
                final resolvedDisplayMode = context.usesDesktopShell
                    ? displayMode
                    : UpdatesDisplayMode.list;
                // Grid renders one card per (manga, day) group; the list
                // renders groups unless grouping is disabled.
                final grouped =
                    resolvedDisplayMode == UpdatesDisplayMode.grid ||
                    groupingMode != UpdatesGroupingMode.disabled;
                final flatIndices = grouped
                    ? <int>[...grouping.headIndex.keys]
                    : <int>[for (var i = 0; i < items.length; i++) i];
                // One block per day section: blocks split exactly where
                // groupUpdatesByDay starts a new section — at the display
                // entry whose date heading renders — so grouped entries never
                // split across pages and every heading is charged against the
                // page height budget.
                final blocks = _dayBlocks(
                  items: items,
                  headerIndices: grouping.headerIndices,
                  flatIndices: flatIndices,
                );

                Widget buildPage(
                  BuildContext context,
                  int start,
                  int end,
                  int columns,
                ) {
                  final builders = <WidgetBuilder>[];

                  bool hasHeading(int flat) =>
                      grouping.headerIndices.contains(flat) &&
                      int.tryParse(items[flat].fetchedAt) != null;
                  String labelFor(int flat) =>
                      int.tryParse(
                        items[flat].fetchedAt,
                      ).toDaysAgoFromSeconds(context);

                  Widget wrapWithDateHeader(
                    int flat,
                    Widget tile, {
                    bool first = false,
                  }) {
                    if (!grouping.headerIndices.contains(flat)) return tile;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        dateHeading(
                          context,
                          int.tryParse(
                            items[flat].fetchedAt,
                          ).toDaysAgoFromSeconds(context),
                          first: first,
                        ),
                        tile,
                      ],
                    );
                  }

                  // The heading at the very top of the page sits flush under
                  // the desktop page line (or the fixed last-updated line
                  // above the list); later headings keep their regular top
                  // padding.
                  bool topHeading() =>
                      builders.isEmpty && !lastUpdatedAboveList;

                  // A page starting mid-day repeats that day's heading at the
                  // top.
                  final midDay = _blockContaining(blocks, start);
                  if (midDay != null &&
                      start > midDay.start &&
                      midDay.headerExtent > 0) {
                    final first = topHeading();
                    final headerFlat = flatIndices[midDay.start];
                    builders.add(
                      (context) =>
                          dateHeading(context, labelFor(headerFlat), first: first),
                    );
                  }

                  if (resolvedDisplayMode == UpdatesDisplayMode.grid) {
                    // The desktop listing's grid composition, scoped to the
                    // window: day headings as full-width rows, cover cards
                    // packed into rows that restart after every heading.
                    final gridDelegate = mangaCoverUniformGridDelegate(
                      gridWidth,
                      fixedColumns,
                      titleBelow: true,
                      extraTitleExtent: _kUpdatesCardSubtitleExtent,
                    );
                    final bleed = isOnDesktopPage(context)
                        ? kMangaCoverCardInset / 2
                        : 0.0;
                    var row = <int>[];
                    // Rows directly under a heading (or the page top) skip the
                    // inter-row top padding, like a section's first row did.
                    var firstRow = true;
                    void flushRow({required bool endOfSection}) {
                      if (row.isEmpty) return;
                      final rowStart = row.first;
                      final count = row.length;
                      builders.add(
                        (context) => DesktopBoxBleed.coverGrid(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: firstRow ? 0 : bleed,
                              bottom: endOfSection ? 0 : 2.0,
                            ),
                            child: GridView.builder(
                              padding: EdgeInsets.zero,
                              primary: false,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: gridDelegate,
                              itemCount: count,
                              itemBuilder: (context, index) => buildGridCard(
                                context,
                                grouping.groups[
                                  grouping.headIndex[
                                    flatIndices[rowStart + index]
                                  ]!
                                ],
                                items,
                              ),
                            ),
                          ),
                        ),
                      );
                      row = <int>[];
                      firstRow = false;
                    }

                    for (var i = start; i < end; i++) {
                      final flat = flatIndices[i];
                      if (hasHeading(flat)) {
                        flushRow(endOfSection: true);
                        final first = topHeading();
                        builders.add(
                          (context) =>
                              dateHeading(context, labelFor(flat), first: first),
                        );
                        firstRow = true;
                      }
                      row.add(i);
                      if (row.length >= columns) flushRow(endOfSection: false);
                    }
                    flushRow(endOfSection: true);
                  } else {
                    for (var i = start; i < end; i++) {
                      final flat = flatIndices[i];
                      final first = topHeading();
                      builders.add(
                        (context) => wrapWithDateHeader(
                          flat,
                          buildItem(context, state, flat),
                          first: first,
                        ),
                      );
                    }
                  }

                  final page = CustomScrollView(
                    slivers: [
                      SliverList.builder(
                        itemCount: builders.length,
                        itemBuilder: (context, index) => builders[index](context),
                      ),
                    ],
                  );
                  // Fetch errors and fill-in progress sit at the bottom of the
                  // page area, directly above the pager bar.
                  final pageError = state.error;
                  final filling = state.isLoading;
                  if (pageError == null && !filling) return page;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      page,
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
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final int columns;
                    final double rowExtent;
                    final double rowSpacing;
                    if (resolvedDisplayMode == UpdatesDisplayMode.grid) {
                      // Mirror the width mangaCoverUniformGridDelegate lays
                      // out at: the page scroll view reserves the desktop
                      // scrollbar gutter, and each grid row bleeds
                      // kMangaCoverCardInset/2 past it on desktop pages.
                      // titleExtent matches titleBelow plus the card subtitle
                      // extent.
                      final bleed = isOnDesktopPage(context)
                          ? kMangaCoverCardInset / 2
                          : 0.0;
                      final gutter = desktopScrollReservesGutter(context)
                          ? kDesktopScrollbarGutter
                          : 0.0;
                      final layout = coverGridPageLayout(
                        width: constraints.maxWidth - gutter + bleed * 2,
                        coverMinWidth: gridWidth,
                        fixedColumns: fixedColumns,
                        titleExtent:
                            kGridTitleExtent + _kUpdatesCardSubtitleExtent,
                      );
                      columns = layout.columns;
                      rowExtent = layout.rowExtent;
                      rowSpacing = 2.0;
                    } else {
                      columns = 1;
                      rowExtent = switch (groupingMode) {
                        UpdatesGroupingMode.disabled =>
                          _kUpdatesListTileExtent,
                        UpdatesGroupingMode.collapsed =>
                          _kUpdatesGroupedTileExtent,
                        UpdatesGroupingMode.expanded =>
                          _kUpdatesExpandedGroupedTileExtent,
                      };
                      rowSpacing = 0;
                    }
                    return PaginatedEntries(
                      pageKey: 'updates',
                      blocks: blocks,
                      columns: columns,
                      rowExtent: rowExtent,
                      rowSpacing: rowSpacing,
                      runningHeaderExtent: kUpdatesDateHeadingExtent,
                      hasNextPage: state.hasNextPage,
                      onLoadMore: fetchNextPage,
                      pageBuilder: (context, start, end) =>
                          buildPage(context, start, end, columns),
                    );
                  },
                );
              },
            ),
          ),
          if (bar != null) bar,
        ],
      ),
    );
  }
}
