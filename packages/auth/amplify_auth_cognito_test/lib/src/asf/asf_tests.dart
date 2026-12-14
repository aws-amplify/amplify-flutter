// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_auth_cognito_dart/amplify_auth_cognito_dart.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:os_detect/os_detect.dart' as os;
import 'package:test/test.dart';

final _logger = AWSLogger().createChild('ASF');

/// Tests that the subset of ASF values guaranteed across all platforms are present.
void runAsfDeviceInfoTests([DependencyManager Function()? getManager]) {
  test('ASFDeviceInfo', () async {
    final deviceInfo =
        getManager?.call().getOrCreate<ASFDeviceInfoCollector>() ??
        ASFDeviceInfoCollector();
    final contextData = await deviceInfo.getNativeContextData();
    _logger.debug('Got context data: $contextData');
    expect(
      contextData,
      isA<ASFContextData>()
          .having((d) => d.clientTimezone, 'clientTimezone', isNotNull)
          .having((d) => d.deviceLanguage, 'deviceLanguage', isNotNull)
          .having((d) => d.deviceName, 'deviceName', isNotNull)
          .having(
            (d) => d.deviceOsReleaseVersion,
            'deviceOsReleaseVersion',
            isNotNull,
          )
          .having((d) => d.screenHeightPixels, 'screenHeightPixels', isNotNull)
          .having((d) => d.screenWidthPixels, 'screenWidthPixels', isNotNull)
          // Regression guard for https://github.com/aws-amplify/amplify-flutter/issues/7678:
          // `thirdPartyDeviceId` must never be the literal settings-key name.
          .having(
            (d) => d.thirdPartyDeviceId,
            'thirdPartyDeviceId',
            isNot('android_id'),
          ),
    );
    if (os.isAndroid) {
      expect(
        contextData.thirdPartyDeviceId,
        allOf(isNotNull, isNotEmpty),
        reason: 'Android must send the real ANDROID_ID value (#7678)',
      );
    }
  });
}
