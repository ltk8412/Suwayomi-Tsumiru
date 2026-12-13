// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/gen/assets.gen.dart';
import '../features/settings/presentation/appearance/widgets/eink_mode/eink_mode_settings.dart';
import '../utils/extensions/custom_extensions.dart';

/// The single flat mark used across the e-ink fork.
class TsumiruLogo extends ConsumerWidget {
  const TsumiruLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Upstream selects themed logo artwork behind this e-ink gate; the fork
    // hardwires e-ink mode on and always renders its flat monochrome mark.
    ref.watch(eInkModeProvider).ifNull();

    return Image.asset(Assets.icons.logoEink.path, width: size, height: size);
  }
}
