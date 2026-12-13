// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'dart:async';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsumiru/src/constants/enum.dart';
import 'package:tsumiru/src/features/manga_book/domain/chapter/chapter_model.dart';
import 'package:tsumiru/src/features/manga_book/domain/chapter/graphql/__generated__/fragment.graphql.dart';
import 'package:tsumiru/src/features/manga_book/domain/manga/graphql/__generated__/fragment.graphql.dart';
import 'package:tsumiru/src/features/manga_book/domain/updates/updates_grouping.dart';
import 'package:tsumiru/src/global_providers/global_providers.dart';
import 'package:tsumiru/src/graphql/__generated__/schema.graphql.dart';
import 'package:tsumiru/src/l10n/generated/app_localizations.dart';
import 'package:tsumiru/src/widgets/entry_paging/entry_pager_bar.dart';
import 'package:tsumiru/src/widgets/entry_paging/updates_paged_view.dart';

Fragment$MangaBaseDto _manga(int id) => Fragment$MangaBaseDto(
  genre: const [],
  id: id,
  initialized: true,
  meta: const [],
  sourceId: '1',
  status: Enum$MangaStatus.ONGOING,
  title: 'Manga $id',
  updateStrategy: Enum$UpdateStrategy.ALWAYS_UPDATE,
  url: 'manga/$id',
  user: Fragment$MangaBaseDto$user(
    inLibrary: true,
    inLibraryAt: '0',
    unreadCount: 0,
  ),
);

/// Minimal fixture chapter; [day] is a distinct calendar day expressed as
/// whole days since epoch so the two groups below never merge.
ChapterWithMangaDto _chapter({required int id, required int day}) =>
    ChapterWithMangaDto(
      chapterNumber: id.toDouble(),
      fetchedAt: '${day * 86400}',
      id: id,
      mangaId: id,
      name: 'Chapter $id',
      pageCount: 10,
      sourceOrder: id,
      uploadDate: '0',
      url: 'chapter/$id',
      meta: const [],
      manga: _manga(id),
      user: Fragment$ChapterWithMangaDto$user(
        isBookmarked: false,
        isDownloaded: false,
        isRead: false,
        lastPageRead: 0,
        lastReadAt: '0',
      ),
    );

void main() {
  testWidgets('day-grouped windows keep a day intact and flip pages', (
    tester,
  ) async {
    // 40 rows over two days: day 1 owns the first 20, day 0 the last 20.
    final items = [
      for (var i = 0; i < 40; i++)
        _chapter(id: i, day: i < 20 ? 1 : 0),
    ];
    final controller = PagingController<int, ChapterWithMangaDto>(
      getNextPageKey: (_) => 1,
      fetchPage: (_) => Completer<List<ChapterWithMangaDto>>().future,
    );
    controller.value = PagingState<int, ChapterWithMangaDto>(
      pages: [items],
      keys: const [1],
      hasNextPage: false,
      isLoading: false,
    );

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: UpdatesPagedView(
              controller: controller,
              groupingMode: UpdatesGroupingMode.disabled,
              displayMode: UpdatesDisplayMode.list,
              gridWidth: 128,
              fixedColumns: 0,
              lastUpdatedAboveList: false,
              groupingFor: (pages) => (
                items: items,
                groups: const <UpdatesGroupedEntry>[],
                headIndex: const <int, int>{},
                groupFlatIndex: const <int, int>{},
                headerIndices: {0, 20},
                sections: const <int, UpdatesDaySection>{},
              ),
              buildItem: (context, state, flatIndex) => Text('row $flatIndex'),
              buildGridCard: (context, group, rows) => const Text('card'),
              dateHeading: (context, label, {bool first = false}) =>
                  const Text('heading'),
              resetList: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(EntryPagerBar), findsOneWidget);
    expect(find.text('row 0'), findsOneWidget);
    expect(find.text('row 39'), findsNothing);
    expect(find.text('heading'), findsOneWidget);

    await tester.tap(find.byIcon(FluentIcons.chevron_right_24_regular));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('row 0'), findsNothing);
    // The second day still has not started, so no second heading yet.
    expect(find.text('heading'), findsOneWidget);
    expect(find.text('row 39'), findsNothing);
  });
}
