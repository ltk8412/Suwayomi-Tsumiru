// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsumiru/src/constants/enum.dart';
import 'package:tsumiru/src/features/browse_center/presentation/source_manga_list/widgets/source_manga_list_view.dart';
import 'package:tsumiru/src/features/manga_book/domain/manga/graphql/__generated__/fragment.graphql.dart';
import 'package:tsumiru/src/features/manga_book/domain/manga/manga_model.dart';
import 'package:tsumiru/src/global_providers/global_providers.dart';
import 'package:tsumiru/src/graphql/__generated__/schema.graphql.dart';
import 'package:tsumiru/src/l10n/generated/app_localizations.dart';
import 'package:tsumiru/src/utils/entry_paging_controller.dart';
import 'package:tsumiru/src/utils/webui_meta/webui_settings.dart';
import 'package:tsumiru/src/widgets/eink_paging/eink_paged_list.dart';
import 'package:tsumiru/src/widgets/entry_paging/entry_pager_bar.dart';

Fragment$MangaDto _manga(int id) => Fragment$MangaDto(
  id: id,
  title: 'manga $id',
  thumbnailUrl: null,
  chapters: Fragment$MangaDto$chapters(totalCount: 4),
  genre: const [],
  initialized: true,
  meta: const [],
  sourceId: '1',
  status: Enum$MangaStatus.ONGOING,
  categories: Fragment$MangaDto$categories(nodes: const []),
  trackRecords: Fragment$MangaDto$trackRecords(nodes: const []),
  updateStrategy: Enum$UpdateStrategy.ALWAYS_UPDATE,
  url: '/manga/$id',
  user: Fragment$MangaDto$user(
    bookmarkCount: 0,
    downloadCount: 1,
    inLibrary: false,
    inLibraryAt: '0',
    unreadCount: 2,
  ),
);

/// One buffered source page of ten entries; the fetch-ahead callback never
/// completes so a fired load-more cannot mutate the state mid-test.
PagingController<int, MangaDto> _bufferedController() {
  final controller = PagingController<int, MangaDto>(
    getNextPageKey: (state) => (state.keys?.last ?? 0) + 1,
    fetchPage: (pageKey) => Completer<List<MangaDto>>().future,
  );
  controller.value = PagingState<int, MangaDto>(
    pages: [
      [for (var i = 0; i < 10; i++) _manga(i)],
    ],
    keys: const [1],
    hasNextPage: false,
    isLoading: false,
  );
  return controller;
}

/// Pumps [SourceMangaListView] with the persisted paging style read from
/// [values] (`entryPagingStyle` is stored as the enum index).
Future<void> _pumpWithStyle(
  WidgetTester tester,
  Map<String, Object> values,
) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      webUiBoolProvider('hideLibraryEntries').overrideWithValue(false),
    ],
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
          body: SourceMangaListView(
            controller: _bufferedController(),
            sourceId: '1',
            selectedIds: const {},
            selecting: false,
            onToggleSelection: (_) {},
          ),
        ),
      ),
    ),
  );
  // Frame 1 lays out and publishes the page starts; frame 2 renders the bar.
  await tester.pump();
  await tester.pump();
}

void main() {
  test('entryPagingStyle round-trips between the two styles', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    // Unset falls back to the fork's pages.
    expect(
      container.read(entryPagingStyleProvider),
      EntryPagingStyle.tsumiruPages,
    );
    // The mixin persists the resolved default on first access (same as every
    // other enum-backed preference), so the key is seeded with index 0.
    expect(
      prefs.getInt('entryPagingStyle'),
      EntryPagingStyle.tsumiruPages.index,
    );

    final notifier = container.read(entryPagingStyleProvider.notifier);
    notifier.update(EntryPagingStyle.einkPagedList);
    expect(
      container.read(entryPagingStyleProvider),
      EntryPagingStyle.einkPagedList,
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      prefs.getInt('entryPagingStyle'),
      EntryPagingStyle.einkPagedList.index,
    );

    notifier.update(EntryPagingStyle.tsumiruPages);
    expect(
      container.read(entryPagingStyleProvider),
      EntryPagingStyle.tsumiruPages,
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      prefs.getInt('entryPagingStyle'),
      EntryPagingStyle.tsumiruPages.index,
    );
  });

  testWidgets('tsumiruPages renders the fork pages', (tester) async {
    await _pumpWithStyle(tester, {});
    expect(tester.takeException(), isNull);
    expect(find.byType(EntryPagerBar), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is EinkPagedList), findsNothing);
    expect(find.text('manga 0'), findsOneWidget);
  });

  testWidgets('einkPagedList renders the merged upstream list', (tester) async {
    await _pumpWithStyle(tester, {
      'entryPagingStyle': EntryPagingStyle.einkPagedList.index,
    });
    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate((w) => w is EinkPagedList<MangaDto>),
      findsOneWidget,
    );
    expect(find.byType(EntryPagerBar), findsNothing);
    expect(find.text('manga 0'), findsOneWidget);
  });
}
