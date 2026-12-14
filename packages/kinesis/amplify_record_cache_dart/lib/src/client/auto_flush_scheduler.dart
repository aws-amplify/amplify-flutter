// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' show min;

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:amplify_record_cache_dart/src/client/record_client.dart';
import 'package:amplify_record_cache_dart/src/exception/record_cache_exception.dart';
import 'package:meta/meta.dart';

/// {@template amplify_record_cache.auto_flush_scheduler}
/// Manages automatic flush scheduling at a fixed interval.
///
/// Takes a [Duration] interval and a [RecordClient].
/// Has `start()` and `stop()` methods, and uses a delay-loop so the next
/// interval doesn't start until the current flush completes.
///
/// Each call to [start] cancels any previously running loop before launching
/// a new one, preventing duplicate concurrent loops.
///
/// While flushes keep failing for credentials and keeping their records,
/// the delay doubles per failure (see [delayFor]).
/// {@endtemplate}
final class AutoFlushScheduler {
  /// {@macro amplify_record_cache.auto_flush_scheduler}
  AutoFlushScheduler({required this._interval, required this._client});

  final Duration _interval;
  final RecordClient _client;
  final Logger _logger = AmplifyLogging.logger('AutoFlushScheduler');
  Completer<void>? _cancellation;

  /// The longest wait between flushes while credentials keep failing,
  /// unless the interval is longer.
  static const maxCredentialsBackoff = Duration(minutes: 15);

  /// The delay before the next flush: [interval] doubled once per flush in
  /// a row that failed for credentials, capped at [maxCredentialsBackoff]
  /// (or [interval], if longer).
  @visibleForTesting
  static Duration delayFor(Duration interval, int credentialsFailureStreak) {
    if (credentialsFailureStreak <= 0 || interval >= maxCredentialsBackoff) {
      return interval;
    }
    final backedOff = interval * (1 << min(credentialsFailureStreak, 20));
    return backedOff < maxCredentialsBackoff
        ? backedOff
        : maxCredentialsBackoff;
  }

  /// Starts the scheduler and resets the client's credentials failure
  /// streak. If already running, cancels the previous loop and starts a new
  /// one.
  void start() {
    _client.resetCredentialsFailureStreak();
    _cancellation?.complete();
    final token = Completer<void>();
    _cancellation = token;
    unawaited(_run(token));
  }

  /// Stops the scheduler.
  void stop() {
    _cancellation?.complete();
    _cancellation = null;
  }

  /// Delay-loop: wait for the interval, flush, repeat.
  /// The next delay doesn't start until the flush completes.
  /// The loop exits when [token] is completed.
  Future<void> _run(Completer<void> token) async {
    while (!token.isCompleted) {
      final delay = delayFor(_interval, _client.credentialsFailureStreak);
      // A cancelable timer, so stop() does not leave a backoff pending.
      final elapsed = Completer<void>();
      final timer = Timer(delay, elapsed.complete);
      await Future.any([elapsed.future, token.future]);
      timer.cancel();
      if (token.isCompleted) break;
      try {
        final result = await _client.flush();
        _logger.debug(
          'Auto-flush completed: ${result.recordsFlushed} records flushed',
        );
      } on Object catch (e) {
        // Defensive catch to prevent scheduler from crashing.
        if (e is RecordCacheCredentialsException &&
            e.cause.disposition == CredentialsDisposition.failLoudly) {
          // A misconfiguration: no retry will fix it.
          _logger.error('Auto-flush failed: credentials not available', e);
        } else {
          _logger.warn('Auto-flush failed', e);
        }
      }
    }
  }
}
