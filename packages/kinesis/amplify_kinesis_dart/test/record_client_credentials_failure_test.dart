// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// What a flush does when the credentials provider fails: the
/// [CredentialsException]'s disposition decides what happens to the cached
/// records, and a retry is counted only for a signed-out provider over the
/// shared cache.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:amplify_kinesis_dart/src/impl/kinesis_record.dart';
import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smithy/smithy.dart';
import 'package:test/test.dart';

import 'helpers/test_storage.dart';

typedef _Body = FutureOr<SendResult> Function(
  String streamName,
  List<Record> records,
);

/// A sender whose answer the test scripts, and which counts its calls.
class _ScriptedSender implements Sender {
  _ScriptedSender(this.body);

  _Body body;
  int calls = 0;

  @override
  Future<SendResult> sendBatch({
    required String streamName,
    required List<Record> records,
  }) async {
    calls++;
    return body(streamName, records);
  }
}

class _MockRecordStorage extends Mock implements RecordStorage {}

class _Plain implements Exception {}

SendResult _accept(String _, List<Record> records) => SendResult(
  successfulIds: records.map((r) => r.id).toList(),
  retryableIds: const [],
  failedIds: const [],
);

_Body _failWith(Exception error) =>
    (_, _) => throw error;

const _signedOut = CredentialsNotSignedInException(
  message: 'signed out',
  recoverySuggestion: 'sign in first',
);
const _expired = CredentialsSessionExpiredException(
  message: 'expired',
  recoverySuggestion: 'sign in again',
);

RecordStorage _storage() => createTestStorage(
  maxCacheBytes: 1024 * 1024,
  maxRecordsPerBatch: 500,
  maxBytesPerBatch: 1024 * 1024,
  maxRecordSizeBytes: 1024,
);

Future<void> _add(RecordStorage storage, String streamName, [int size = 1]) =>
    storage.addRecord(
      createKinesisRecordInputNow(
        data: Uint8List(size),
        partitionKey: 'k',
        streamName: streamName,
      ),
    );

Future<List<Record>> _records(RecordStorage storage) async =>
    (await storage.getRecordsByStream()).values.expand((r) => r).toList();

/// The [CredentialsException] a flush threw as
/// [RecordCacheCredentialsException], checking the texts carried over.
Future<CredentialsException> _credentialsFailure(RecordClient client) async {
  try {
    await client.flush();
  } on RecordCacheCredentialsException catch (e) {
    expect(e.message, e.cause.message);
    expect(e.recoverySuggestion, e.cause.recoverySuggestion);
    return e.cause;
  }
  fail('expected the flush to throw RecordCacheCredentialsException');
}

void main() {
  group('RecordClient credentials failures', () {
    group('each disposition', () {
      const kept = <CredentialsException>[
        _expired,
        CredentialsUnknownException(
          message: 'offline',
          recoverySuggestion: 'r',
        ),
        CredentialsStorageUnavailableException(
          reason: StorageUnavailableReason.locked,
          message: 'locked',
          recoverySuggestion: 'r',
        ),
        CredentialsNotConfiguredException(
          message: 'no identity pool',
          recoverySuggestion: 'r',
        ),
        CredentialsStorageUnavailableException(
          reason: StorageUnavailableReason.denied,
          message: 'denied',
          recoverySuggestion: 'r',
        ),
      ];
      for (final error in kept) {
        for (final ownsCache in [true, false]) {
          test(
            '${error.disposition.name} (${error.runtimeType}, ownsCache '
            '$ownsCache) keeps the records without counting a retry',
            () async {
              // Given: two records in two streams, maxRetries 2, and a sender
              // that fails with a credentials error that keeps records
              // When: the client flushes more often than maxRetries, then the
              // provider recovers and it flushes again
              // Then: each failing flush throws the provider's error after one
              // send, the streak counts one per flush, no retry is counted,
              // and the last flush sends both records
              final storage = _storage();
              addTearDown(storage.close);
              await _add(storage, 'stream-a');
              await _add(storage, 'stream-b');
              final sender = _ScriptedSender(_failWith(error));
              final client = RecordClient(
                storage: storage,
                sender: sender,
                maxRetries: 2,
                ownsCache: ownsCache,
              );

              for (var attempt = 1; attempt <= 4; attempt++) {
                expect(await _credentialsFailure(client), same(error));
                expect(client.credentialsFailureStreak, attempt);
                expect(sender.calls, attempt);
              }
              final left = await _records(storage);
              expect(left.map((r) => r.retryCount), [0, 0]);

              sender.body = _accept;
              expect((await client.flush()).recordsFlushed, 2);
              expect(await _records(storage), isEmpty);
              expect(client.credentialsFailureStreak, 0);
            },
          );
        }
      }

      test(
        'discard deletes what was cached when the flush began, in every stream',
        () async {
          // Given: two records in two streams in a cache the client owns, and
          // a sender that adds a third record while it is asked, then fails
          // with notSignedIn
          // When: the client flushes
          // Then: it throws the notSignedIn, the two records cached at the
          // start are gone, the third is kept, and the cache size counts
          // only the third
          final storage = _storage();
          addTearDown(storage.close);
          await _add(storage, 'stream-a');
          await _add(storage, 'stream-b');
          final sender = _ScriptedSender((_, _) async {
            await _add(storage, 'stream-a', 7);
            throw _signedOut;
          });
          final client = RecordClient(
            storage: storage,
            sender: sender,
            maxRetries: 2,
            ownsCache: true,
          );

          expect(await _credentialsFailure(client), same(_signedOut));

          final left = await _records(storage);
          expect(left.map((r) => r.dataSize), [8]);
          expect(storage.getCurrentCacheSize(), 8);
          expect(client.credentialsFailureStreak, 0);
        },
      );

      test('a discard whose delete fails still throws the credentials '
          'failure', () async {
        // Given: an owned cache holding one record whose discard fails, and
        // a sender that fails with notSignedIn
        // When: the client flushes
        // Then: it throws the notSignedIn, not the delete's error, the
        // delete was tried once, and the streak is 0
        final storage = _MockRecordStorage();
        final record = Record(
          id: 1,
          streamName: 'stream',
          partitionKey: 'k',
          data: Uint8List(1),
          dataSize: 1,
          retryCount: 0,
          createdAt: 0,
        );
        when(storage.maxRecordId).thenAnswer((_) async => 1);
        when(storage.getRecordsByStream).thenAnswer(
          (_) async => {
            'stream': [record],
          },
        );
        when(() => storage.deleteRecordsUpTo(any()))
            .thenThrow(const RecordCacheDatabaseException('locked', 'retry'));
        final client = RecordClient(
          storage: storage,
          sender: _ScriptedSender(_failWith(_signedOut)),
          maxRetries: 2,
          ownsCache: true,
        );

        expect(await _credentialsFailure(client), same(_signedOut));
        verify(() => storage.deleteRecordsUpTo(1)).called(1);
        expect(client.credentialsFailureStreak, 0);
      });

      test(
        'discard in a shared cache deletes nothing and counts a retry',
        () async {
          // Given: one cache shared by two clients, each with a record in its
          // own stream; the first client's sender fails with notSignedIn,
          // the second's accepts
          // When: the first client flushes, then the second
          // Then: the first throws the notSignedIn and both records stay,
          // the failed request's with one retry counted; the second sends
          // both
          final storage = _storage();
          addTearDown(storage.close);
          await _add(storage, 'other-stream');
          await _add(storage, 'signed-out-stream');
          final signedOut = RecordClient(
            storage: storage,
            sender: _ScriptedSender(_failWith(_signedOut)),
            maxRetries: 2,
          );
          final other = RecordClient(
            storage: storage,
            sender: _ScriptedSender(_accept),
            maxRetries: 2,
          );

          expect(await _credentialsFailure(signedOut), same(_signedOut));
          final kept = await _records(storage);
          final flushed = await other.flush();

          expect(kept.map((r) => r.retryCount).toList()..sort(), [0, 1]);
          expect(flushed.recordsFlushed, 2);
        },
      );

      test(
        'a shared cache record expires after maxRetries + 1 discards',
        () async {
          // Given: a shared cache client with maxRetries 2, one record, and a
          // sender that fails with notSignedIn
          // When: the client flushes three times
          // Then: every flush throws the notSignedIn, the record has two
          // retries after two flushes, and the third removes it
          final storage = _storage();
          addTearDown(storage.close);
          await _add(storage, 'stream');
          final client = RecordClient(
            storage: storage,
            sender: _ScriptedSender(_failWith(_signedOut)),
            maxRetries: 2,
          );

          await _credentialsFailure(client);
          await _credentialsFailure(client);
          final afterTwo = await _records(storage);
          await _credentialsFailure(client);

          expect(afterTwo.map((r) => r.retryCount), [2]);
          expect(await _records(storage), isEmpty);
        },
      );
    });

    group('what is not a credentials failure', () {
      test('any other error counts a retry and ends the streak', () async {
        // Given: a record, one credentials failure counted, then a sender
        // that fails with a plain error, then with an SDK error
        // When: the client flushes after each
        // Then: the plain error is rethrown as is and the SDK error is
        // skipped; each counts one retry and ends the streak
        final storage = _storage();
        addTearDown(storage.close);
        await _add(storage, 'stream');
        final sender = _ScriptedSender(_failWith(_expired));
        final client = RecordClient(
          storage: storage,
          sender: sender,
          maxRetries: 5,
        );

        await _credentialsFailure(client);
        expect(client.credentialsFailureStreak, 1);

        sender.body = _failWith(_Plain());
        await expectLater(client.flush(), throwsA(isA<_Plain>()));
        expect(client.credentialsFailureStreak, 0);
        expect((await _records(storage)).single.retryCount, 1);

        sender.body = _failWith(_expired);
        await _credentialsFailure(client);
        expect(client.credentialsFailureStreak, 1);

        sender.body = _failWith(
          const UnknownSmithyHttpException(statusCode: 500, body: 'error'),
        );
        expect((await client.flush()).recordsFlushed, 0);
        expect(client.credentialsFailureStreak, 0);
        expect((await _records(storage)).single.retryCount, 2);
      });
    });

    group('the streak', () {
      test('counts credentials failures in a row', () async {
        // Given: a record and a sender that fails with sessionExpired
        // When: the client flushes three times, the sender accepts and it
        // flushes again, then it fails twice more, the streak is reset, it
        // fails once more and a flush with nothing to send follows
        // Then: the streak reads 1, 2, 3, 0, 1, 2, 0, 0
        final storage = _storage();
        addTearDown(storage.close);
        await _add(storage, 'stream');
        final sender = _ScriptedSender(_failWith(_expired));
        final client = RecordClient(
          storage: storage,
          sender: sender,
          maxRetries: 5,
        );

        final streaks = <int>[];
        for (var i = 0; i < 3; i++) {
          await _credentialsFailure(client);
          streaks.add(client.credentialsFailureStreak);
        }
        sender.body = _accept;
        await client.flush();
        streaks.add(client.credentialsFailureStreak);
        await _add(storage, 'stream');
        sender.body = _failWith(_expired);
        for (var i = 0; i < 2; i++) {
          await _credentialsFailure(client);
          streaks.add(client.credentialsFailureStreak);
        }
        client.resetCredentialsFailureStreak();
        streaks.add(client.credentialsFailureStreak);
        await _credentialsFailure(client);
        await storage.clearRecords();
        await client.flush();
        streaks.add(client.credentialsFailureStreak);

        expect(streaks, [1, 2, 3, 0, 1, 2, 0, 0]);
      });

      for (final ownsCache in [true, false]) {
        test('a discard ends it (ownsCache $ownsCache)', () async {
          // Given: two records and a sender that fails with sessionExpired
          // twice
          // When: the sender then fails with notSignedIn, twice
          // Then: the streak reads 1, 2, then 0 after each discard
          final storage = _storage();
          addTearDown(storage.close);
          await _add(storage, 'stream');
          await _add(storage, 'stream');
          final sender = _ScriptedSender(_failWith(_expired));
          final client = RecordClient(
            storage: storage,
            sender: sender,
            maxRetries: 5,
            ownsCache: ownsCache,
          );

          final streaks = <int>[];
          for (var i = 0; i < 2; i++) {
            await _credentialsFailure(client);
            streaks.add(client.credentialsFailureStreak);
          }
          sender.body = _failWith(_signedOut);
          await _credentialsFailure(client);
          streaks.add(client.credentialsFailureStreak);
          // An owned cache is empty by now: give the second discard a request.
          await _add(storage, 'stream');
          await _credentialsFailure(client);
          streaks.add(client.credentialsFailureStreak);

          expect(streaks, [1, 2, 0, 0]);
        });
      }
    });

    group('interleavings', () {
      test('a flush during a failing flush reports in progress and changes '
          'nothing', () async {
        // Given: a record and a sender that holds the first flush until
        // released, then fails with sessionExpired
        // When: a second flush is called while the first is held, then the
        // first is released
        // Then: the second returns flushInProgress at once with the streak
        // still 0; the first then throws, the streak is 1 and the record is
        // kept with no retry
        final storage = _storage();
        addTearDown(storage.close);
        await _add(storage, 'stream');
        final release = Completer<void>();
        final entered = Completer<void>();
        final sender = _ScriptedSender((_, _) async {
          entered.complete();
          await release.future;
          throw _expired;
        });
        final client = RecordClient(
          storage: storage,
          sender: sender,
          maxRetries: 5,
        );

        final first = _credentialsFailure(client);
        await entered.future;
        final second = await client.flush();
        expect(second.flushInProgress, isTrue);
        expect(client.credentialsFailureStreak, 0);

        release.complete();
        expect(await first, same(_expired));
        expect(client.credentialsFailureStreak, 1);
        expect(sender.calls, 1);
        expect((await _records(storage)).single.retryCount, 0);
      });

      test('a flush during a discarding flush cannot delete a record added '
          'meanwhile', () async {
        // Given: a record in an owned cache and a sender that holds the
        // first flush, then fails with notSignedIn
        // When: while the first is held, a record is added and a second
        // flush is called; then the first is released
        // Then: the second reports in progress, and after the discard only
        // the record added meanwhile is left
        final storage = _storage();
        addTearDown(storage.close);
        await _add(storage, 'stream');
        final release = Completer<void>();
        final entered = Completer<void>();
        final client = RecordClient(
          storage: storage,
          sender: _ScriptedSender((_, _) async {
            entered.complete();
            await release.future;
            throw _signedOut;
          }),
          maxRetries: 5,
          ownsCache: true,
        );

        final first = _credentialsFailure(client);
        await entered.future;
        await _add(storage, 'stream', 3);
        expect((await client.flush()).flushInProgress, isTrue);
        release.complete();
        await first;

        expect((await _records(storage)).map((r) => r.dataSize), [4]);
      });
    });
  });
}
