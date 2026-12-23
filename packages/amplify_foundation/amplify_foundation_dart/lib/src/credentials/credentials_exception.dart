// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/src/amplify_exception/amplify_exception.dart';
import 'package:amplify_foundation_dart/src/credentials/storage_unavailable_reason.dart';
import 'package:meta/meta.dart';

/// {@template amplify_foundation_dart.credentials_disposition}
/// What a consumer holding buffered work should do about a
/// [CredentialsException].
///
/// May gain values in a minor release. Treat a value you do not recognize
/// as [retryWithBackoff]: it must never cost buffered work.
/// {@endtemplate}
@experimental
enum CredentialsDisposition {
  /// Discard the work buffered so far and do not retry it. New work can
  /// succeed once the session is signed in again.
  discard,

  /// Keep buffered work and retry after the user signs in again.
  retryAfterReauthentication,

  /// Transient. Keep buffered work and retry with backoff.
  retryWithBackoff,

  /// A misconfiguration that retrying will not fix. Surface it.
  failLoudly,
}

/// {@template amplify_foundation_dart.credentials_exception}
/// Why a credentials provider could not vend credentials.
///
/// Read [disposition] rather than matching on the subtype: subtypes may be
/// added in a minor release.
/// {@endtemplate}
@experimental
sealed class CredentialsException extends AmplifyException {
  /// {@macro amplify_foundation_dart.credentials_exception}
  const CredentialsException({
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });

  /// Returns [error] unchanged if it is already a [CredentialsException],
  /// otherwise wraps it as a [CredentialsUnknownException].
  static CredentialsException from(
    Object error, {
    required String message,
    required String recoverySuggestion,
  }) => switch (error) {
    final CredentialsException e => e,
    _ => CredentialsUnknownException(
      message: message,
      recoverySuggestion: recoverySuggestion,
      cause: error,
    ),
  };

  /// The action this failure calls for.
  CredentialsDisposition get disposition => switch (this) {
    CredentialsNotSignedInException() => CredentialsDisposition.discard,
    CredentialsSessionExpiredException() =>
      CredentialsDisposition.retryAfterReauthentication,
    CredentialsStorageUnavailableException(:final reason) => switch (reason) {
      StorageUnavailableReason.locked || StorageUnavailableReason.interrupted =>
        CredentialsDisposition.retryWithBackoff,
      StorageUnavailableReason.denied => CredentialsDisposition.failLoudly,
    },
    CredentialsNotConfiguredException() => CredentialsDisposition.failLoudly,
    // An unrecognized failure must not cause buffered work to be discarded.
    CredentialsUnknownException() => CredentialsDisposition.retryWithBackoff,
  };
}

/// {@template amplify_foundation_dart.credentials_not_signed_in_exception}
/// Resolution was attempted against a signed-out session.
/// {@endtemplate}
@experimental
final class CredentialsNotSignedInException extends CredentialsException {
  /// {@macro amplify_foundation_dart.credentials_not_signed_in_exception}
  const CredentialsNotSignedInException({
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });
}

/// {@template amplify_foundation_dart.credentials_session_expired_exception}
/// The refresh token expired or was revoked, so the session needs a fresh
/// sign-in.
/// {@endtemplate}
@experimental
final class CredentialsSessionExpiredException extends CredentialsException {
  /// {@macro amplify_foundation_dart.credentials_session_expired_exception}
  const CredentialsSessionExpiredException({
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });
}

/// {@template amplify_foundation_dart.credentials_storage_unavailable_exception}
/// Secure storage could not be read or written. This is not "signed out".
/// {@endtemplate}
@experimental
final class CredentialsStorageUnavailableException
    extends CredentialsException {
  /// {@macro amplify_foundation_dart.credentials_storage_unavailable_exception}
  const CredentialsStorageUnavailableException({
    required this.reason,
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });

  /// Why storage was unavailable.
  final StorageUnavailableReason reason;
}

/// {@template amplify_foundation_dart.credentials_not_configured_exception}
/// The provider cannot vend this kind of credential in its current
/// configuration, e.g. AWS credentials from a session with no identity pool.
/// {@endtemplate}
@experimental
final class CredentialsNotConfiguredException extends CredentialsException {
  /// {@macro amplify_foundation_dart.credentials_not_configured_exception}
  const CredentialsNotConfiguredException({
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });
}

/// {@template amplify_foundation_dart.credentials_unknown_exception}
/// A failure that does not fall into the other categories.
/// {@endtemplate}
@experimental
final class CredentialsUnknownException extends CredentialsException {
  /// {@macro amplify_foundation_dart.credentials_unknown_exception}
  const CredentialsUnknownException({
    required super.message,
    required super.recoverySuggestion,
    super.cause,
  });
}
