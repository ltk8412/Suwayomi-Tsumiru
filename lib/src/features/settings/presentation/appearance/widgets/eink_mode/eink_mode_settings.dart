// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../../constants/db_keys.dart';
import '../../../../../../utils/mixin/shared_preferences_client_mixin.dart';
import '../../../../../../utils/platform/eink/eink_mode_providers.dart';
import '../../../../../../utils/platform/eink_device.dart';

part 'eink_mode_settings.g.dart';

/// Tsumiru-Eink is always in e-ink mode.
///
/// Upstream Tsumiru keeps an optional e-ink mode with a toggle, a first-run
/// offer, a settings snapshot for turning the mode back off, and auto-off on
/// a new device. This fork is e-ink-only, so the mode is hardwired on: there
/// is no toggle UI and no off state to restore. The provider is kept so
/// upstream code that gates on `eInkModeProvider` keeps compiling and always
/// takes the e-ink path.
@riverpod
class EInkMode extends _$EInkMode with SharedPreferenceClientMixin<bool> {
  @override
  bool? build() => true;
}

/// Whether native EPD full refresh is available on this device.
///
/// True when upstream's multi-vendor refresh specs recognize the device, or
/// when Tsumiru-Eink's Meebook/Boyue probe channel fired at least once (the
/// probe is persisted after a success; see `ensureNativeRefreshProbed`).
@riverpod
bool einkNativeRefreshActive(Ref ref) =>
    ref.watch(eInkModeProvider) == true &&
    ((ref.watch(einkNativeRefreshProvider).value ?? false) ||
        (ref.watch(nativeRefreshAvailableProvider) ?? false));

@riverpod
class EInkDevice extends _$EInkDevice with SharedPreferenceClientMixin<String> {
  @override
  String? build() => initialize(DBKeys.einkDevice);
}

/// Records which e-ink device was detected and marks detection as done.
///
/// Detection only keeps device bookkeeping in this fork — it never offers,
/// enables, or disables e-ink mode (the mode is always on). The saved device
/// id is kept so it can be displayed or used for device-specific behavior.
Future<void> applyEinkDetectionResult(
  SharedPreferences prefs,
  Map<String, String>? info,
) async {
  if (info == null) return;
  await prefs.setBool(DBKeys.einkDetectionDone.name, true);
  if (info['eink'] != 'true') return;
  await prefs.setString(DBKeys.einkDevice.name, einkDeviceString(info));
}
