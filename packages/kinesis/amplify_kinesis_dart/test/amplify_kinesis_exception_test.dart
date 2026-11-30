// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart'
    show
        CredentialsDisposition,
        CredentialsNotConfiguredException,
        CredentialsSessionExpiredException;
import 'package:amplify_kinesis_dart/src/exception/amplify_kinesis_exception.dart';
import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:test/test.dart';

void main() {
  group('AmplifyKinesisException.from', () {
    test('passes through AmplifyKinesisException unchanged', () {
      const original = KinesisStorageException('msg');
      final result = AmplifyKinesisException.from(original);
      expect(identical(result, original), isTrue);
    });

    test(
      'converts RecordCacheValidationException to KinesisValidationException',
      () {
        const cause = RecordCacheValidationException('bad input', 'fix it');
        final result = AmplifyKinesisException.from(cause);
        expect(result, isA<KinesisValidationException>());
        expect(result.message, 'bad input');
        expect(result.recoverySuggestion, 'fix it');
      },
    );

    test(
      'converts RecordCacheDatabaseException to KinesisStorageException',
      () {
        final underlying = Exception('sqlite error');
        final cause = RecordCacheDatabaseException(
          'db error',
          'retry',
          underlying,
        );
        final result = AmplifyKinesisException.from(cause);
        expect(result, isA<KinesisStorageException>());
        expect(result.message, 'db error');
        expect(result.recoverySuggestion, 'retry');
        expect(result.underlyingException, underlying);
      },
    );

    test('converts RecordCacheLimitExceededException to KinesisLimitExceededException', () {
      const cause = RecordCacheLimitExceededException(
        'cache full',
        'flush first',
      );
      final result = AmplifyKinesisException.from(cause);
      expect(result, isA<KinesisLimitExceededException>());
      expect(result.message, 'cache full');
      expect(result.recoverySuggestion, 'flush first');
    });

    test('converts RecordCacheCredentialsException to '
        'KinesisCredentialsException', () {
      // Given: a RecordCacheCredentialsException carrying a provider's error
      // When: it is converted with from
      // Then: the result is KinesisCredentialsException with the provider's
      // message, recovery suggestion and error
      const cause = CredentialsNotConfiguredException(
        message: 'no identity pool',
        recoverySuggestion: 'configure one',
      );
      final result = AmplifyKinesisException.from(
        RecordCacheCredentialsException(cause),
      );
      expect(result, isA<KinesisCredentialsException>());
      expect(result.message, 'no identity pool');
      expect(result.recoverySuggestion, 'configure one');
      expect(result.underlyingException, same(cause));
      expect(
        (result.underlyingException! as CredentialsNotConfiguredException)
            .disposition,
        CredentialsDisposition.failLoudly,
      );
    });

    test('converts CredentialsException to KinesisCredentialsException', () {
      // Given: a CredentialsException thrown by a credentials provider
      // When: it is converted with from
      // Then: the result is KinesisCredentialsException with the provider's
      // message and recovery suggestion, and the CredentialsException as its
      // underlying exception
      const cause = CredentialsSessionExpiredException(
        message: 'session expired',
        recoverySuggestion: 'sign in again',
      );
      final result = AmplifyKinesisException.from(cause);
      expect(result, isA<KinesisCredentialsException>());
      expect(result.message, 'session expired');
      expect(result.recoverySuggestion, 'sign in again');
      expect(result.underlyingException, same(cause));
    });

    test('converts unknown Exception to KinesisUnknownException', () {
      final cause = Exception('something unexpected');
      final result = AmplifyKinesisException.from(cause);
      expect(result, isA<KinesisUnknownException>());
      expect(result.underlyingException, cause);
    });

    test('converts non-Exception error to KinesisUnknownException', () {
      const error = 'a string error';
      final result = AmplifyKinesisException.from(error);
      expect(result, isA<KinesisUnknownException>());
      expect(result.message, 'a string error');
      expect(result.underlyingException, isNull);
    });
  });
}
