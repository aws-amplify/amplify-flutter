// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

@TestOn('browser')
library;

import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:amplify_record_cache_dart/src/storage/record_storage_indexeddb.dart';
import 'package:test/test.dart';

import 'helpers/delete_up_to_tests.dart';

void main() {
  defineDeleteUpToTests('IndexedDbRecordStorage', () async {
    final storage = await createPlatformRecordStorage(
      identifier: 'delete_up_to',
      storagePath: null,
      maxCacheBytes: 1024 * 1024,
      maxRecordsPerBatch: 500,
      maxBytesPerBatch: 1024 * 1024,
      maxRecordSizeBytes: 1024,
      dbPrefix: 'record_cache_test_',
      storeName: 'delete_up_to_records',
    );
    expect(storage, isA<IndexedDbRecordStorage>());
    await storage.clearRecords();
    return storage;
  });
}
