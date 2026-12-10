// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Tests that pin two behaviours of today's state machines that a standalone
// Cognito engine has to change. Each asserts today's behaviour and flips when
// the change lands; the test then asserts the fixed behaviour and stays as a
// regression test.

import 'package:amplify_auth_cognito_dart/src/credentials/cognito_keys.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/credential_store_keys.dart';
import 'package:amplify_auth_cognito_dart/src/state/cognito_state_machine.dart';
import 'package:amplify_auth_cognito_test/common/mock_config.dart';
import 'package:amplify_auth_cognito_test/common/mock_secure_storage.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:amplify_secure_storage_dart/amplify_secure_storage_dart.dart';
import 'package:test/test.dart';

class _Closeable implements Closeable {
  bool isClosed = false;

  @override
  void close() => isClosed = true;
}

void main() {
  late SecureStorageInterface secureStorage;
  late CognitoAuthStateMachine stateMachine;

  setUp(() {
    secureStorage = MockSecureStorage();
    stateMachine = CognitoAuthStateMachine(
      dependencyManager: DependencyManager()
        ..addInstance(secureStorage)
        ..addInstance(mockConfig.auth!),
    );
  });

  group(
    'Closing the state machine manager does not close its dependencies',
    () {
      // Today `close()` closes the machines and their streams, but not the
      // dependencies registered on the manager (worker isolates, Cognito and
      // HTTP clients, storage). The plugin's `reset()` closes them. A
      // standalone engine has no such owner, so its `close()` must close the
      // dependencies it created and leave its caller's open. Flips when it
      // does.
      test('a closeable dependency stays open', () async {
        final dependency = _Closeable();
        stateMachine.addInstance<_Closeable>(dependency);

        await stateMachine.close();

        expect(dependency.isClosed, isFalse);
      });
    },
  );

  group('A second credential load returns the cached result', () {
    // Today a credential load returns the cached result once there is one,
    // so a newer token written to storage by another isolate, tab or process
    // is not seen. A standalone engine that shares storage with other
    // sessions needs a load that re-reads storage. Flips when a load can.
    test('after storage changed', () async {
      final userPoolKeys = CognitoUserPoolKeys(
        mockConfig.auth!.userPoolClientId!,
      );
      seedStorage(
        secureStorage,
        userPoolKeys: userPoolKeys,
        version: CredentialStoreVersion.v1,
      );

      final first = await stateMachine.loadCredentials();
      expect(first.userPoolTokens?.refreshToken, refreshToken);

      // Another writer stores a newer refresh token.
      await secureStorage.write(
        key: userPoolKeys[CognitoUserPoolKey.refreshToken],
        value: 'newerRefreshToken',
      );

      final second = await stateMachine.loadCredentials();
      expect(second.userPoolTokens?.refreshToken, refreshToken);

      await stateMachine.close();
    });
  });
}
