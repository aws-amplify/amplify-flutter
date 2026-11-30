// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// `AmplifyKinesisClientOptions.cacheIdentifier`: a cache of its own per
/// identifier, within one region.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:amplify_kinesis_dart/amplify_kinesis_dart.dart';
import 'package:test/test.dart';

class _StaticProvider implements AWSCredentialsProvider {
  @override
  Future<AWSCredentials> resolve() async =>
      const StaticCredentials('akid', 'secret');
}

void main() {
  group('AmplifyKinesisClient cacheIdentifier', () {
    const region = 'us-unit-1';
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('kinesis_cache_id_');
    });

    tearDown(() => directory.deleteSync(recursive: true));

    Future<AmplifyKinesisClient> makeClient({String? cacheIdentifier}) async {
      final client = await AmplifyKinesisClient.create(
        region: region,
        credentialsProvider: _StaticProvider(),
        storagePath: directory.path,
        options: AmplifyKinesisClientOptions(
          flushStrategy: const FlushNone(),
          cacheIdentifier: cacheIdentifier,
        ),
      );
      addTearDown(client.close);
      return client;
    }

    Future<void> record(AmplifyKinesisClient client) async {
      final result = await client.record(
        data: Uint8List.fromList([1]),
        partitionKey: 'key',
        streamName: 'stream',
      );
      expect(result, isA<Ok<RecordData>>());
    }

    Future<int> clear(AmplifyKinesisClient client) async =>
        switch (await client.clearCache()) {
          Ok(:final value) => value.recordsCleared,
          Error(:final error) => throw error,
        };

    Set<String> files() =>
        directory.listSync().map((f) => f.uri.pathSegments.last).toSet();

    test('clients with different identifiers keep separate caches', () async {
      // Given: in one region, two clients with different cache identifiers,
      // and a third with the first's
      // When: the first records, then the second and the third clear their
      // caches
      // Then: the second clears nothing and the third clears the record
      final first = await makeClient(cacheIdentifier: 'work');
      final second = await makeClient(cacheIdentifier: 'home');
      final third = await makeClient(cacheIdentifier: 'work');

      await record(first);

      expect(await clear(second), 0);
      expect(await clear(third), 1);
    });

    test('a client without an identifier keeps the region cache', () async {
      // Given: a client with no cache identifier and one with an identifier
      // When: the first records, then the second clears, then the first
      // Then: the region file is named as before the option existed, the
      // named cache's file holds the identifier's hash and not the
      // identifier, the named client clears nothing and the shared one
      // clears its record
      final shared = await makeClient();
      final named = await makeClient(cacheIdentifier: 'work');

      await record(shared);
      final clearedByNamed = await clear(named);
      final clearedByShared = await clear(shared);

      expect(
        files(),
        containsAll([
          'com.amplify.kinesis_records_$region.sqlite',
          'com.amplify.kinesis_records_${region}_'
              '00e13ed7af55b27622f1d6eab5bec0147e68efe28dc2b12461117afa1a5ed40e'
              '.sqlite',
        ]),
      );
      expect(files().where((f) => f.contains('work')), isEmpty);
      expect(clearedByNamed, 0);
      expect(clearedByShared, 1);
    });

    test('an empty identifier throws KinesisValidationException', () async {
      // Given: options with an empty cache identifier
      // When: a client is created
      // Then: it throws KinesisValidationException and opens no cache
      await expectLater(
        makeClient(cacheIdentifier: ''),
        throwsA(isA<KinesisValidationException>()),
      );
      expect(files(), isEmpty);
    });
  });
}
