// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/amplify_foundation_dart.dart';
import 'package:test/test.dart';

class _FakeAccessTokenProvider implements AccessTokenProvider {
  const _FakeAccessTokenProvider(this._token);

  final String? _token;

  @override
  Future<String> accessToken() async {
    final token = _token;
    if (token == null) {
      throw const CredentialsSessionExpiredException(
        message: 'expired',
        recoverySuggestion: 'sign in again',
      );
    }
    return token;
  }
}

void main() {
  group('AccessTokenProvider', () {
    test('a consumer takes any implementation', () async {
      // Given: a provider that vends a token, and one whose session expired
      // When: a consumer asks each for a token
      // Then: the first returns its token, the second throws a
      // CredentialsException that keeps buffered work
      const AccessTokenProvider signedIn = _FakeAccessTokenProvider('token');
      const AccessTokenProvider expired = _FakeAccessTokenProvider(null);

      expect(await signedIn.accessToken(), 'token');
      await expectLater(
        expired.accessToken(),
        throwsA(
          isA<CredentialsException>().having(
            (e) => e.disposition,
            'disposition',
            CredentialsDisposition.retryAfterReauthentication,
          ),
        ),
      );
    });
  });
}
