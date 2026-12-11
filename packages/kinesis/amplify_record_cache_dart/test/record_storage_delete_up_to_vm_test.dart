// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:drift/native.dart';
import 'package:test/test.dart';

import 'helpers/delete_up_to_tests.dart';

void main() {
  defineDeleteUpToTests(
    'SqliteRecordStorage',
    () => SqliteRecordStorage.create(
      database: RecordCacheDatabase.forTesting(NativeDatabase.memory()),
      maxCacheBytes: 1024 * 1024,
      maxRecordsPerBatch: 500,
      maxBytesPerBatch: 1024 * 1024,
      maxRecordSizeBytes: 1024,
    ),
  );
  defineDeleteUpToTests(
    'InMemoryRecordStorage',
    () async => InMemoryRecordStorage(
      maxCacheBytes: 1024 * 1024,
      maxRecordsPerBatch: 500,
      maxBytesPerBatch: 1024 * 1024,
      maxRecordSizeBytes: 1024,
    ),
  );
}
