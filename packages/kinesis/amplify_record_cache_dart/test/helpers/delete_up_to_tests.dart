// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:test/test.dart';

/// `maxRecordId` and `deleteRecordsUpTo`, against the storage [create]
/// returns. [create] must return an empty storage.
void defineDeleteUpToTests(
  String name,
  Future<RecordStorage> Function() create,
) {
  group('$name maxRecordId and deleteRecordsUpTo', () {
    late RecordStorage storage;

    setUp(() async {
      storage = await create();
    });

    tearDown(() => storage.close());

    Future<void> add(String streamName, int size) => storage.addRecord(
      RecordInput.now(
        data: Uint8List(size),
        streamName: streamName,
        dataSize: size,
      ),
    );

    Future<List<Record>> all() async =>
        (await storage.getRecordsByStream()).values.expand((r) => r).toList();

    test('maxRecordId is null when empty', () async {
      // Given: an empty storage
      // When: the largest record id is read
      // Then: it is null
      expect(await storage.maxRecordId(), isNull);
    });

    test('maxRecordId is the newest record id', () async {
      // Given: three records in two streams
      // When: the largest record id is read
      // Then: it is the id of the last record added
      await add('a', 1);
      await add('b', 1);
      await add('a', 1);
      final ids = (await all()).map((r) => r.id).toList();
      expect(await storage.maxRecordId(), ids.reduce((a, b) => a > b ? a : b));
    });

    test('deleteRecordsUpTo deletes in every stream and keeps the size '
        'accurate', () async {
      // Given: two records in two streams, the largest id read, then a
      // third record added
      // When: records up to that id are deleted
      // Then: only the third record is left, and the cache size counts it
      // alone
      await add('a', 2);
      await add('b', 3);
      final upTo = await storage.maxRecordId();
      await add('a', 5);
      expect(storage.getCurrentCacheSize(), 10);

      await storage.deleteRecordsUpTo(upTo!);

      final left = await all();
      expect(left, hasLength(1));
      expect(left.single.id, greaterThan(upTo));
      expect(left.single.dataSize, 5);
      expect(storage.getCurrentCacheSize(), 5);
      expect(await storage.getRecordCount(), 1);
    });

    test('ids keep growing after deleteRecordsUpTo', () async {
      // Given: a record deleted with deleteRecordsUpTo
      // When: another record is added
      // Then: its id is above the deleted one, so a later discard of the
      // old id cannot reach it
      await add('a', 1);
      final upTo = (await storage.maxRecordId())!;
      await storage.deleteRecordsUpTo(upTo);
      await add('a', 1);

      expect(await storage.maxRecordId(), greaterThan(upTo));
      await storage.deleteRecordsUpTo(upTo);
      expect(await storage.getRecordCount(), 1);
    });
  });
}
