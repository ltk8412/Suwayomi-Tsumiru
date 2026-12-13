// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsumiru/src/features/manga_book/domain/manga/graphql/__generated__/fragment.graphql.dart';
import 'package:tsumiru/src/global_providers/global_providers.dart';
import 'package:tsumiru/src/graphql/__generated__/schema.graphql.dart';
import 'package:tsumiru/src/l10n/generated/app_localizations.dart';
import 'package:tsumiru/src/widgets/entry_paging/entry_pager_bar.dart';
import 'package:tsumiru/src/widgets/entry_paging/library_paged_view.dart';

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

/// Pumps a fixed 400×800 harness around [LibraryPagedView] with [total]
/// entries, recording every `[start, end)` window the page builder renders
/// into [windows].
Future<void> _pumpHarness(
  WidgetTester tester, {
  required ProviderContainer container,
  required List<(int, int)> windows,
  required int total,
}) async {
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
          body: LibraryPagedView(
            pageKey: 'test-cat',
            items: [for (var i = 0; i < total; i++) _manga(i)],
            optionsCategoryId: null,
            pageBuilder: (context, start, end) {
              windows.add((start, end));
              // Scrollable so an over-full page can never overflow the harness.
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = start; i < end; i++) Text('manga $i'),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  // Frame 1 computes the page starts, frame 2 renders the pager bar from them.
  await tester.pump();
}

void main() {
  testWidgets('windows N entries and flips to the next window', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    const total = 40;
    final windows = <(int, int)>[];
    await _pumpHarness(
      tester,
      container: container,
      windows: windows,
      total: total,
    );

    expect(find.byType(EntryPagerBar), findsOneWidget);
    expect(find.textContaining('Page 1'), findsOneWidget);
    expect(windows, isNotEmpty);
    final first = windows.last;
    expect(first.$1, 0, reason: 'page 1 starts at the first entry');
    expect(
      first.$2,
      lessThan(total),
      reason: 'one viewport must not hold every entry',
    );
    expect(find.text('manga 0'), findsOneWidget);
    expect(find.text('manga ${total - 1}'), findsNothing);

    await tester.tap(find.byIcon(FluentIcons.chevron_right_24_regular));
    await tester.pump();

    expect(find.textContaining('Page 2'), findsOneWidget);
    final second = windows.last;
    expect(second.$1, first.$2, reason: 'page 2 continues where page 1 ended');
    expect(find.text('manga 0'), findsNothing);
  });
}
