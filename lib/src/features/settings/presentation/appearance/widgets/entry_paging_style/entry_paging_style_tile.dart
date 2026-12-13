// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../constants/enum.dart';
import '../../../../../../utils/entry_paging_controller.dart';
import '../../../../../../utils/extensions/custom_extensions.dart';
import '../../../../../../utils/motion/reduce_motion.dart';
import '../../../../../../widgets/popup_widgets/radio_list_popup.dart';

class EntryPagingStyleTile extends ConsumerWidget {
  const EntryPagingStyleTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style =
        ref.watch(entryPagingStyleProvider) ?? EntryPagingStyle.tsumiruPages;
    return ListTile(
      title: Text(context.l10n.entryPagingStyle),
      subtitle: Text(style.toLocale(context)),
      onTap: () => showDialog(
        context: context,
        animationStyle: context.motionStyle,
        builder: (context) => RadioListPopup<EntryPagingStyle>(
          title: context.l10n.entryPagingStyle,
          optionList: EntryPagingStyle.values,
          value: style,
          getOptionTitle: (option) => option.toLocale(context),
          onChange: (option) {
            ref.read(entryPagingStyleProvider.notifier).update(option);
            Navigator.pop(context);
          },
        ),
      ),
    );
  }
}
