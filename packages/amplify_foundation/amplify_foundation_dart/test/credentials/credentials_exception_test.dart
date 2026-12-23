// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:test/test.dart';

class _Foreign implements Exception {}

void main() {
  group('CredentialsException', () {
    group('disposition', () {
      test('notSignedIn discards', () {
        // Given: a notSignedIn failure
        // When: a consumer reads its disposition
        // Then: it is discard
        const error = CredentialsNotSignedInException(
          message: 'signed out',
          recoverySuggestion: 'sign in first',
        );
        expect(error.disposition, CredentialsDisposition.discard);
      });

      test('sessionExpired retries after reauthentication', () {
        // Given: a sessionExpired failure
        // When: a consumer reads its disposition
        // Then: it is retryAfterReauthentication, so buffered work is kept
        const error = CredentialsSessionExpiredException(
          message: 'expired',
          recoverySuggestion: 'sign in again',
        );
        expect(
          error.disposition,
          CredentialsDisposition.retryAfterReauthentication,
        );
      });

      for (final reason in [
        StorageUnavailableReason.locked,
        StorageUnavailableReason.interrupted,
      ]) {
        test('storageUnavailable(${reason.name}) retries with backoff', () {
          // Given: a transient storageUnavailable failure
          // When: a consumer reads its disposition
          // Then: it is retryWithBackoff, never discard
          final error = CredentialsStorageUnavailableException(
            reason: reason,
            message: 'unreadable',
            recoverySuggestion: 'retry',
          );
          expect(error.disposition, CredentialsDisposition.retryWithBackoff);
          expect(error.reason, reason);
        });
      }

      test('storageUnavailable(denied) fails loudly', () {
        // Given: a storageUnavailable failure caused by a misconfiguration
        // When: a consumer reads its disposition
        // Then: it is failLoudly
        const error = CredentialsStorageUnavailableException(
          reason: StorageUnavailableReason.denied,
          message: 'no entitlement',
          recoverySuggestion: 'fix the access group',
        );
        expect(error.disposition, CredentialsDisposition.failLoudly);
      });

      test('notConfigured fails loudly', () {
        // Given: a notConfigured failure
        // When: a consumer reads its disposition
        // Then: it is failLoudly
        const error = CredentialsNotConfiguredException(
          message: 'no identity pool',
          recoverySuggestion: 'configure an identity pool',
        );
        expect(error.disposition, CredentialsDisposition.failLoudly);
      });

      test('unknown retries with backoff', () {
        // Given: an unknown failure
        // When: a consumer reads its disposition
        // Then: it is retryWithBackoff, never discard
        const error = CredentialsUnknownException(
          message: 'no idea',
          recoverySuggestion: 'none',
        );
        expect(error.disposition, CredentialsDisposition.retryWithBackoff);
      });
    });

    test('every subtype carries message, suggestion and cause', () {
      // Given: each subtype built with a message, suggestion and cause
      // When: read through AmplifyException
      // Then: all three are returned
      final cause = _Foreign();
      final errors = <CredentialsException>[
        CredentialsNotSignedInException(
          message: 'd1',
          recoverySuggestion: 'r1',
          cause: cause,
        ),
        CredentialsSessionExpiredException(
          message: 'd2',
          recoverySuggestion: 'r2',
          cause: cause,
        ),
        CredentialsStorageUnavailableException(
          reason: StorageUnavailableReason.locked,
          message: 'd3',
          recoverySuggestion: 'r3',
          cause: cause,
        ),
        CredentialsUnknownException(
          message: 'd4',
          recoverySuggestion: 'r4',
          cause: cause,
        ),
        CredentialsNotConfiguredException(
          message: 'd5',
          recoverySuggestion: 'r5',
          cause: cause,
        ),
      ];
      for (final (index, error) in errors.indexed) {
        expect(error, isA<AmplifyException>());
        expect(error.message, 'd${index + 1}');
        expect(error.recoverySuggestion, 'r${index + 1}');
        expect(error.cause, same(cause));
      }
    });

    group('from', () {
      test('returns an existing CredentialsException unchanged', () {
        // Given: an existing CredentialsException
        // When: it is passed through from
        // Then: the same instance is returned, with its disposition intact
        const original = CredentialsNotSignedInException(
          message: 'signed out',
          recoverySuggestion: 'sign in',
        );
        final result = CredentialsException.from(
          original,
          message: 'ignored',
          recoverySuggestion: 'ignored',
        );
        expect(result, same(original));
        expect(result.disposition, CredentialsDisposition.discard);
        expect(result.message, 'signed out');
      });

      test('wraps any other error as unknown', () {
        // Given: an error that is not a CredentialsException
        // When: it is passed through from
        // Then: it becomes unknown, keeping the error as its cause
        final foreign = _Foreign();
        final result = CredentialsException.from(
          foreign,
          message: 'd',
          recoverySuggestion: 'r',
        );
        expect(result, isA<CredentialsUnknownException>());
        expect(result.disposition, CredentialsDisposition.retryWithBackoff);
        expect(result.message, 'd');
        expect(result.recoverySuggestion, 'r');
        expect(result.cause, same(foreign));
      });
    });
  });
}
