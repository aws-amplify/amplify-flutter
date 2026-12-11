// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// A flush whose credentials provider fails, through the real SDK client:
/// the provider's [CredentialsException] reaches `flush()` unwrapped and is
/// returned as [FirehoseCredentialsException].
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:amplify_firehose_dart/amplify_firehose_dart.dart';
import 'package:amplify_firehose_dart/src/impl/firehose_sender.dart';
import 'package:amplify_firehose_dart/src/sdk/firehose.dart' as sdk;
import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:amplify_foundation_dart_bridge/amplify_foundation_dart_bridge.dart';
import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:aws_common/aws_common.dart' show AWSHttpResponse;
import 'package:aws_common/testing.dart';
import 'package:drift/native.dart';
import 'package:test/test.dart';

/// A provider that fails with [error], or vends fixed credentials when it
/// is null, and counts its calls.
class _Provider implements AWSCredentialsProvider {
  _Provider([this.error]);

  final CredentialsException? error;
  int calls = 0;

  @override
  Future<AWSCredentials> resolve() async {
    calls++;
    final error = this.error;
    if (error != null) throw error;
    return const StaticCredentials('akid', 'secret');
  }
}

const _signedOut = CredentialsNotSignedInException(
  message: 'signed out',
  recoverySuggestion: 'sign in first',
);
const _expired = CredentialsSessionExpiredException(
  message: 'expired',
  recoverySuggestion: 'sign in again',
);

void main() {
  group('AmplifyFirehoseClient credentials failures', () {
    const region = 'us-unit-1';
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('firehose_credentials_');
    });

    tearDown(() => directory.deleteSync(recursive: true));

    Future<AmplifyFirehoseClient> makeClient(
      CredentialsException error, {
      String? cacheIdentifier,
      int maxRetries = 5,
    }) async {
      final client = await AmplifyFirehoseClient.create(
        region: region,
        credentialsProvider: _Provider(error),
        storagePath: directory.path,
        options: AmplifyFirehoseClientOptions(
          maxRetries: maxRetries,
          flushStrategy: const FlushNone(),
          cacheIdentifier: cacheIdentifier,
        ),
      );
      addTearDown(client.close);
      final recorded = await client.record(
        data: Uint8List.fromList([1]),
        streamName: 'stream',
      );
      expect(recorded, isA<Ok<RecordData>>());
      return client;
    }

    /// The [CredentialsException] under the [FirehoseCredentialsException] a
    /// flush returned.
    Future<CredentialsException> credentialsFailure(
      AmplifyFirehoseClient client,
    ) async {
      final result = await client.flush();
      if (result case Error(error: final FirehoseCredentialsException e)) {
        final cause = e.underlyingException! as CredentialsException;
        expect(e.message, cause.message);
        expect(e.recoverySuggestion, cause.recoverySuggestion);
        return cause;
      }
      fail('expected FirehoseCredentialsException, got $result');
    }

    Future<int> clear(AmplifyFirehoseClient client) async =>
        switch (await client.clearCache()) {
          Ok(:final value) => value.recordsCleared,
          Error(:final error) => throw error,
        };

    test('an expired session keeps the records', () async {
      // Given: a client with a cache of its own, maxRetries 1, a provider
      // that fails with sessionExpired, and one cached record
      // When: it flushes three times, then clears its cache
      // Then: every flush returns FirehoseCredentialsException with the
      // provider's error underneath, and the record is still cached
      final client = await makeClient(
        _expired,
        cacheIdentifier: 'work',
        maxRetries: 1,
      );

      for (var i = 0; i < 3; i++) {
        expect(await credentialsFailure(client), same(_expired));
      }
      expect(await clear(client), 1);
    });

    test('a signed-out session discards only a cache of its own', () async {
      // Given: a client with a cache of its own and one over the shared
      // cache, whose providers fail with notSignedIn, each with one record
      // When: each flushes, then clears its cache
      // Then: both flushes return the notSignedIn; the own cache was
      // discarded, and the shared cache's record is still there
      final own = await makeClient(_signedOut, cacheIdentifier: 'work');
      final shared = await makeClient(_signedOut);

      expect(await credentialsFailure(own), same(_signedOut));
      expect(await credentialsFailure(shared), same(_signedOut));

      expect(await clear(own), 0);
      expect(await clear(shared), 1);
    });

    test('a signed-out record in the shared cache expires after the retry '
        'limit', () async {
      // Given: a shared cache client with maxRetries 1, a provider that
      // fails with notSignedIn, and one record
      // When: it flushes twice, then clears its cache
      // Then: both flushes return the notSignedIn, and the record expired
      // after maxRetries + 1 failures
      final client = await makeClient(_signedOut, maxRetries: 1);

      await credentialsFailure(client);
      await credentialsFailure(client);

      expect(await clear(client), 0);
    });
  });

  group('credentials failure through the signer', () {
    test('reaches RecordClient unwrapped and is not retried', () async {
      // Given: a FirehoseClient over a mock HTTP client, signing with
      // SmithyCredentialsProviderBridge over a provider that fails with
      // sessionExpired, behind a FirehoseSender and a RecordClient with one
      // record
      // When: the RecordClient flushes
      // Then: it throws RecordCacheCredentialsException whose cause is the
      // provider's own instance, the provider was asked once, and no
      // request was sent
      final provider = _Provider(_expired);
      var requests = 0;
      final storage = SqliteRecordStorage(
        database: RecordCacheDatabase.forTesting(NativeDatabase.memory()),
        maxCacheBytes: 1024,
        maxRecordsPerBatch: 500,
        maxBytesPerBatch: 1024,
        maxRecordSizeBytes: 1024,
      );
      final client = RecordClient(
        storage: storage,
        sender: FirehoseSender(
          firehoseClient: sdk.FirehoseClient(
            region: 'us-east-1',
            credentialsProvider: SmithyCredentialsProviderBridge(provider),
            client: MockAWSHttpClient((request, _) {
              requests++;
              return AWSHttpResponse(statusCode: 500);
            }),
          ),
          maxRetries: 5,
        ),
        maxRetries: 5,
      );
      addTearDown(client.close);
      await client.record(
        RecordInput.now(
          data: Uint8List.fromList([1]),
          streamName: 'stream',
          dataSize: 1,
        ),
      );

      await expectLater(
        client.flush(),
        throwsA(
          isA<RecordCacheCredentialsException>().having(
            (e) => e.cause,
            'cause',
            same(_expired),
          ),
        ),
      );
      expect(provider.calls, 1);
      expect(requests, 0);
    });
  });
}
