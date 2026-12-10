// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Gates G3 (storage operations), G5 (logs) and G6 (Hub events): each flow
// scenario's recording must match its golden files.

@Timeout(Duration(minutes: 10))
library;

import 'package:aws_common/aws_common.dart';
import 'package:test/test.dart';

import 'support/golden_files.dart';
import 'support/harness.dart';
import 'support/platform_differences.dart';
import 'support/scenarios.dart';

void main() {
  late GoldenFiles files;

  setUpAll(() async => files = await GoldenFiles.open());
  tearDownAll(() => files.close());

  group('flow goldens', () {
    for (final scenario in flowScenarios) {
      group(scenario.name, () {
        Future<void> compare(
          String fixture,
          Object? Function(GoldenRecording recording) select, {
          Object? Function(Object? json)? compareOnly,
        }) async {
          final value = await files.captureStable(
            compareOnly: compareOnly,
            () async {
              final recording = await scenario.record();
              return {
                'scenario': scenario.name,
                'description': scenario.description,
                ...(select(recording)! as Map<String, Object?>),
              };
            },
          );
          await files.expectMatches(
            '$fixture/${scenario.name}.json',
            value,
            compareOnly: compareOnly,
          );
        }

        test(
          'storage operations',
          () => compare('GoldenStorageOps', (r) => {'ops': r.storageOps}),
          onPlatform: scenario.name == 'hosted_ui_sign_in_sign_out'
              ? browserHostedUiSignOut
              : null,
        );
        test(
          'logs',
          () => compare(
            'GoldenLogs',
            (r) => {'logs': r.logs},
            compareOnly: zIsWeb ? withoutWorkerLines : null,
          ),
        );
        test(
          'hub events',
          () => compare(
            'GoldenHubEvents',
            (r) => {'events': r.hubEvents, 'results': r.steps},
          ),
        );
      });
    }
  });
}
