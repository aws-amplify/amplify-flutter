// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:aft/aft.dart';
import 'package:test/test.dart';

void main() {
  group('pubPublishArgs', () {
    test('passes --force for a real publish so pub does not prompt', () {
      expect(pubPublishArgs(dryRun: false), ['pub', 'publish', '--force']);
    });

    test('passes only --dry-run for a dry run', () {
      expect(pubPublishArgs(dryRun: true), ['pub', 'publish', '--dry-run']);
    });
  });
}
