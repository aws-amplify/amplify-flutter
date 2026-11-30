// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// The auto-flush backs off while flushes fail for credentials and keep
/// their records.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:amplify_kinesis_dart/src/impl/kinesis_record.dart';
import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

typedef _Body = Future<SendResult> Function(List<Record> records);

class _ScriptedSender implements Sender {
  _ScriptedSender(this.body);

  _Body body;
  int calls = 0;

  @override
  Future<SendResult> sendBatch({
    required String streamName,
    required List<Record> records,
  }) {
    calls++;
    return body(records);
  }
}

class _Sink implements LogSink {
  final List<LogLevel> levels = [];

  @override
  bool isEnabled(LogLevel logLevel) => true;

  @override
  void emit(LogMessage message) {
    if (message.name == 'AutoFlushScheduler' &&
        message.level <= LogLevel.warn) {
      levels.add(message.level);
    }
  }
}

_Body _failWith(Exception error) =>
    (_) => Future.error(error);

/// Keeps the records and completes the flush.
Future<SendResult> _retryable(List<Record> records) async => SendResult(
  successfulIds: const [],
  retryableIds: records.map((r) => r.id).toList(),
  failedIds: const [],
);

const _expired = CredentialsSessionExpiredException(
  message: 'expired',
  recoverySuggestion: 'sign in again',
);
const _signedOut = CredentialsNotSignedInException(
  message: 'signed out',
  recoverySuggestion: 'sign in first',
);

const _second = Duration(seconds: 1);

InMemoryRecordStorage _storageWithOneRecord(FakeAsync async) {
  final storage = InMemoryRecordStorage(
    maxCacheBytes: 1024,
    maxRecordsPerBatch: 500,
    maxBytesPerBatch: 1024,
    maxRecordSizeBytes: 1024,
  );
  unawaited(
    storage.addRecord(
      createKinesisRecordInputNow(
        data: Uint8List(1),
        partitionKey: 'k',
        streamName: 'stream',
      ),
    ),
  );
  async.flushMicrotasks();
  return storage;
}

void main() {
  group('AutoFlushScheduler credentials backoff', () {
    test('delayFor doubles with the streak up to its cap', () {
      // Given: an interval of 30 seconds, and one of an hour
      // When: the delay is computed for streaks from 0 up
      // Then: it is the interval with no failure, doubles per failure up to
      // 15 minutes and stays there, and an hour is never shortened
      int delay(Duration interval, int streak) =>
          AutoFlushScheduler.delayFor(interval, streak).inSeconds;
      const thirty = Duration(seconds: 30);
      const hour = Duration(hours: 1);
      expect(
        [for (var s = 0; s <= 6; s++) delay(thirty, s)],
        [30, 60, 120, 240, 480, 900, 900],
      );
      expect(delay(thirty, 1000000), 900);
      expect([for (var s = 0; s <= 2; s++) delay(hour, s)], [3600, 3600, 3600]);
    });

    test('backs off while credentials keep failing, and start() resets '
        'it', () {
      fakeAsync((async) {
        // Given: a 1-second scheduler over a client whose sender always
        // fails with sessionExpired, and one cached record
        // When: it runs for 8.5 seconds, then start() is called again
        // Then: it flushed at 1, 3 and 7 seconds rather than 8 times; the
        // restart resets the streak at once, and the next flush comes one
        // interval later
        final sender = _ScriptedSender(_failWith(_expired));
        final client = RecordClient(
          storage: _storageWithOneRecord(async),
          sender: sender,
          maxRetries: 5,
        );
        final scheduler = AutoFlushScheduler(interval: _second, client: client)
          ..start();

        async.elapse(const Duration(milliseconds: 8500));
        expect(sender.calls, 3);
        expect(client.credentialsFailureStreak, 3);

        scheduler.start();
        expect(client.credentialsFailureStreak, 0);
        async.elapse(const Duration(milliseconds: 1100));
        expect(sender.calls, 4);
        scheduler.stop();
      });
    });

    test('stop() during a backoff ends the loop and leaves no timer', () {
      fakeAsync((async) {
        // Given: a scheduler three credentials failures into a backoff,
        // waiting 8 seconds for its next flush
        // When: stop() is called halfway through the wait
        // Then: no flush happens afterwards, even 30 minutes later, and no
        // timer is left pending
        final sender = _ScriptedSender(_failWith(_expired));
        final client = RecordClient(
          storage: _storageWithOneRecord(async),
          sender: sender,
          maxRetries: 5,
        );
        final scheduler = AutoFlushScheduler(interval: _second, client: client)
          ..start();
        async.elapse(const Duration(seconds: 11));
        expect(sender.calls, 3);

        scheduler.stop();
        async
          ..flushMicrotasks()
          ..elapse(const Duration(minutes: 30));

        expect(sender.calls, 3);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a manual flush during a backoff ends the streak but not the wait '
        'under way', () {
      fakeAsync((async) {
        // Given: a scheduler three failures into a backoff, its next flush
        // due at 15 seconds
        // When: at 7.5 seconds the provider recovers and a manual flush
        // completes
        // Then: the streak is 0 at once; the scheduled flush still comes at
        // 15 seconds, and the next one interval after it
        final sender = _ScriptedSender(_failWith(_expired));
        final client = RecordClient(
          storage: _storageWithOneRecord(async),
          sender: sender,
          maxRetries: 50,
        );
        final scheduler = AutoFlushScheduler(interval: _second, client: client)
          ..start();
        async.elapse(const Duration(milliseconds: 7500));
        expect(sender.calls, 3);

        sender.body = _retryable;
        unawaited(client.flush());
        async.flushMicrotasks();
        expect(sender.calls, 4);
        expect(client.credentialsFailureStreak, 0);

        async.elapse(const Duration(milliseconds: 7400));
        expect(sender.calls, 4);
        async.elapse(const Duration(milliseconds: 200));
        expect(sender.calls, 5);
        async.elapse(_second);
        expect(sender.calls, 6);
        scheduler.stop();
      });
    });

    test('a scheduled flush during a manual flush skips and keeps its '
        'interval', () {
      fakeAsync((async) {
        // Given: a 1-second scheduler and a manual flush held in its send
        // When: the scheduled flush comes due while the manual one is held,
        // then the manual one fails with sessionExpired
        // Then: the scheduled flush sends nothing; the manual one counts the
        // streak; the scheduler, which read the streak before that failure,
        // flushes again one interval later and only then backs off
        final release = Completer<void>();
        final sender = _ScriptedSender((_) async {
          await release.future;
          throw _expired;
        });
        final client = RecordClient(
          storage: _storageWithOneRecord(async),
          sender: sender,
          maxRetries: 5,
        );
        Object? manualError;
        unawaited(
          client.flush().then<void>(
            (_) {},
            onError: (Object e) => manualError = e,
          ),
        );
        async.flushMicrotasks();
        final scheduler = AutoFlushScheduler(interval: _second, client: client)
          ..start();

        async.elapse(const Duration(milliseconds: 1100));
        expect(sender.calls, 1);
        release.complete();
        async.flushMicrotasks();
        expect(manualError, isA<RecordCacheCredentialsException>());
        expect(client.credentialsFailureStreak, 1);

        async.elapse(_second);
        expect(sender.calls, 2);
        expect(client.credentialsFailureStreak, 2);
        async.elapse(const Duration(milliseconds: 3800));
        expect(sender.calls, 2);
        async.elapse(const Duration(milliseconds: 200));
        expect(sender.calls, 3);
        scheduler.stop();
      });
    });

    test('does not back off for a discard in a shared cache', () {
      fakeAsync((async) {
        // Given: a 1-second scheduler over a shared cache client with
        // maxRetries 2 whose sender fails with notSignedIn, and one record
        // When: it runs for 3.5 seconds
        // Then: it flushed at 1, 2 and 3 seconds, the third removed the
        // record, and the streak is 0
        final storage = _storageWithOneRecord(async);
        final sender = _ScriptedSender(_failWith(_signedOut));
        final client = RecordClient(
          storage: storage,
          sender: sender,
          maxRetries: 2,
        );
        final scheduler = AutoFlushScheduler(interval: _second, client: client)
          ..start();

        async.elapse(const Duration(milliseconds: 3500));
        scheduler.stop();
        int? count;
        unawaited(storage.getRecordCount().then((c) => count = c));
        async.flushMicrotasks();

        expect(sender.calls, 3);
        expect(count, 0);
        expect(client.credentialsFailureStreak, 0);
      });
    });

    for (final (error, level) in [
      (
        const CredentialsNotConfiguredException(
          message: 'no identity pool',
          recoverySuggestion: 'configure one',
        ),
        LogLevel.error,
      ),
      (
        const CredentialsStorageUnavailableException(
          reason: StorageUnavailableReason.denied,
          message: 'denied',
          recoverySuggestion: 'fix the entitlement',
        ),
        LogLevel.error,
      ),
      (_expired, LogLevel.warn),
    ]) {
      test('logs a ${error.disposition.name} failure at ${level.name}', () {
        fakeAsync((async) {
          // Given: a log sink, and a scheduler over a client whose sender
          // fails with the given credentials error
          // When: the first scheduled flush fails
          // Then: a misconfiguration is logged as an error, anything else
          // as a warning
          final sink = _Sink();
          AmplifyLogging.addSink(sink);
          addTearDown(() => AmplifyLogging.removeSink(sink));
          final client = RecordClient(
            storage: _storageWithOneRecord(async),
            sender: _ScriptedSender(_failWith(error)),
            maxRetries: 5,
          );
          // Built after the sink is added: a logger binds the sinks
          // registered when it is created.
          final scheduler = AutoFlushScheduler(
            interval: _second,
            client: client,
          )..start();

          async.elapse(const Duration(milliseconds: 1100));
          scheduler.stop();

          expect(sink.levels, [level]);
        });
      });
    }
  });
}
