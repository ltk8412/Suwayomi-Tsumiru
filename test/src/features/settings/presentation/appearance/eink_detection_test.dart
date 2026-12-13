// Copyright (c) 2026 Contributors to the Suwayomi project
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsumiru/src/constants/db_keys.dart';
import 'package:tsumiru/src/features/settings/presentation/appearance/widgets/eink_mode/eink_mode_settings.dart';

Map<String, String> booxInfo({String eink = 'true'}) => {
  'brand': 'onyx',
  'manufacturer': 'onyx',
  'model': 'GoColor7_2',
  'device': 'GoColor7_2',
  'product': 'GoColor7_2',
  'hardware': 'mt8768',
  'eink': eink,
};

void main() {
  test('detection on an e-ink device records the device id', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await applyEinkDetectionResult(prefs, booxInfo());

    expect(prefs.getBool(DBKeys.einkDetectionDone.name), isTrue);
    expect(prefs.getString(DBKeys.einkDevice.name), 'onyx/GoColor7_2');
  });

  test('detection on a non-e-ink device only marks detection done', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await applyEinkDetectionResult(prefs, booxInfo(eink: 'false'));

    expect(prefs.getBool(DBKeys.einkDetectionDone.name), isTrue);
    expect(prefs.getString(DBKeys.einkDevice.name), isNull);
  });

  test('no detection info leaves prefs untouched', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await applyEinkDetectionResult(prefs, null);

    expect(prefs.getBool(DBKeys.einkDetectionDone.name), isNull);
    expect(prefs.getString(DBKeys.einkDevice.name), isNull);
  });
}
