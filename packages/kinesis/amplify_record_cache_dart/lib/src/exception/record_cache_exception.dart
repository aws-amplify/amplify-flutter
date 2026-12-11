// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:meta/meta.dart';

/// {@template amplify_record_cache.record_cache_exception}
/// Internal error type used by RecordClient / RecordStorage.
///
/// Mapped to the public exception hierarchy at the client boundary
/// (e.g. `AmplifyKinesisException.from` or `AmplifyFirehoseException.from`).
/// {@endtemplate}
sealed class RecordCacheException implements Exception {
  /// Creates a [RecordCacheException].
  const RecordCacheException(
    this.message,
    this.recoverySuggestion, [
    this.cause,
  ]);

  /// A message describing the error.
  final String message;

  /// A suggestion for how to recover from the error.
  final String recoverySuggestion;

  /// The underlying cause of the error, if any.
  final Object? cause;

  @override
  String toString() {
    final buf = StringBuffer('RecordCacheException: $message');
    if (cause != null) buf.write('\nCaused by: $cause');
    return buf.toString();
  }
}

/// Database operation failed.
final class RecordCacheDatabaseException extends RecordCacheException {
  /// Creates a [RecordCacheDatabaseException].
  const RecordCacheDatabaseException(
    super.message,
    super.recoverySuggestion, [
    super.cause,
  ]);
}

/// Cache limit exceeded — no space for new records.
final class RecordCacheLimitExceededException extends RecordCacheException {
  /// Creates a [RecordCacheLimitExceededException].
  const RecordCacheLimitExceededException(
    super.message,
    super.recoverySuggestion, [
    super.cause,
  ]);
}

/// Record input validation failed (e.g. oversized record).
final class RecordCacheValidationException extends RecordCacheException {
  /// Creates a [RecordCacheValidationException].
  const RecordCacheValidationException(
    super.message,
    super.recoverySuggestion, [
    super.cause,
  ]);
}

/// The credentials provider threw a [CredentialsException], which stopped
/// the flush. Carries the provider's message and recovery suggestion.
@experimental
final class RecordCacheCredentialsException extends RecordCacheException {
  /// Creates a [RecordCacheCredentialsException] wrapping [cause].
  RecordCacheCredentialsException(CredentialsException cause)
    : super(cause.message, cause.recoverySuggestion, cause);

  @override
  CredentialsException get cause => super.cause! as CredentialsException;
}
