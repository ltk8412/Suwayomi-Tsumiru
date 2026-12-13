// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../constants/db_keys.dart';
import '../constants/enum.dart';
import 'mixin/shared_preferences_client_mixin.dart';

/// Which paged layout the entry surfaces (Library, Browse, Updates) render
/// with; defaults to [EntryPagingStyle.tsumiruPages] so the fork's viewport
/// pages stay the active behavior until the user opts into upstream's
/// e-ink paged lists.
final entryPagingStyleProvider =
    NotifierProvider<EntryPagingStylePref, EntryPagingStyle?>(
      EntryPagingStylePref.new,
    );

class EntryPagingStylePref extends Notifier<EntryPagingStyle?>
    with SharedPreferenceEnumClientMixin<EntryPagingStyle> {
  @override
  EntryPagingStyle? build() => initialize(
    DBKeys.entryPagingStyle,
    enumList: EntryPagingStyle.values,
  );
}
