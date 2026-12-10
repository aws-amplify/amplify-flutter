// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Runs the Auth plugin over the test package's mock Cognito clients and a
/// recording secure storage, and collects what it did.
library;

import 'dart:async';

import 'package:amplify_auth_cognito_dart/amplify_auth_cognito_dart.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/legacy_credential_provider.dart';
import 'package:amplify_auth_cognito_dart/src/flows/hosted_ui/hosted_ui_platform.dart';
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity.dart';
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity_provider.dart';
import 'package:amplify_auth_cognito_dart/src/state/cognito_state_machine.dart';
import 'package:amplify_auth_cognito_dart/src/state/state.dart';
import 'package:amplify_auth_cognito_test/amplify_auth_cognito_test.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:aws_common/testing.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'recorders.dart';

/// Device data that does not depend on the host, so log lines and requests
/// are the same on every machine.
final class FixedASFDeviceInfoCollector extends ASFDeviceInfoCollector {
  const FixedASFDeviceInfoCollector() : super.base();

  @override
  String get clientTimezone => '+00:00';

  @override
  Future<ASFContextData> getNativeContextData() async => ASFContextData(
    deviceName: 'golden-device',
    thirdPartyDeviceId: 'golden-third-party-device-id',
    deviceFingerprint: 'golden/fingerprint',
    clientTimezone: clientTimezone,
    applicationName: 'golden-app',
    applicationVersion: '1.0.0',
    deviceLanguage: 'en-US',
    deviceOsReleaseVersion: 'golden-os/1.0',
    screenHeightPixels: 800,
    screenWidthPixels: 600,
  );
}

/// One run of the plugin, from construction to `close`.
class GoldenSession {
  GoldenSession._(this.plugin, this.storage, this.logs, this.hub);

  /// Creates the plugin over a recording storage that [seed] fills first.
  ///
  /// Hosted UI sign-in runs against [goldenOAuthServer] unless
  /// [hostedUiPlatformFactory] is given. HTTP requests of the real Cognito
  /// clients go to [httpHandler], by default [identityPoolHttp].
  static Future<GoldenSession> start({
    void Function(RecordingSecureStorage storage)? seed,
    LegacyCredentialProvider? legacyCredentialProvider,
    HostedUiPlatformFactory? hostedUiPlatformFactory,
    MockRequestHandler? httpHandler,
  }) async {
    final storage = StorageRecorder();
    seed?.call(storage.auth);
    storage.ops.clear();
    storage.writes.clear();
    final logs = LogRecorder();
    AWSLogger()
      ..logLevel = LogLevel.verbose
      ..registerPlugin(logs);
    final hub = HubRecorder();
    final plugin = AmplifyAuthCognitoDart(
      secureStorageFactory: storage.call,
      hostedUiPlatformFactory:
          hostedUiPlatformFactory ?? goldenHostedUiPlatformFactory,
    );
    plugin.stateMachine
      ..addInstance<ASFDeviceInfoCollector>(const FixedASFDeviceInfoCollector())
      ..addInstance<http.Client>(goldenOAuthServer.httpClient)
      // Identity pool calls made before a scenario installs its mocks (during
      // configure) get the same fixed answers; any other call that no mock
      // answers fails at once instead of reaching the network.
      ..addInstance<AWSHttpClient>(
        MockAWSHttpClient(httpHandler ?? identityPoolHttp),
      );
    if (legacyCredentialProvider != null) {
      plugin.stateMachine.addInstance<LegacyCredentialProvider>(
        legacyCredentialProvider,
      );
    }
    return GoldenSession._(plugin, storage, logs, hub);
  }

  /// The plugin.
  final AmplifyAuthCognitoDart plugin;

  /// The plugin's state machine manager.
  CognitoAuthStateMachine get stateMachine => plugin.stateMachine;

  /// The storage operations.
  final StorageRecorder storage;

  /// The log lines.
  final LogRecorder logs;

  /// The Hub events.
  final HubRecorder hub;

  /// The outcome of each [step], in order.
  final List<Map<String, Object?>> steps = [];

  /// Configures the plugin with [config] (the test package's default
  /// configuration when omitted).
  Future<void> configure([AmplifyOutputs? config]) => step(
    'configure',
    () => plugin.configure(
      config: config ?? mockConfig,
      authProviderRepo: AmplifyAuthProviderRepository(),
    ),
  );

  /// Replaces the user pool client with [client].
  void useUserPool(MockCognitoIdentityProviderClient client) =>
      stateMachine.addInstance<CognitoIdentityProviderClient>(client);

  /// Replaces the identity pool client with [client].
  void useIdentityPool(MockCognitoIdentityClient client) =>
      stateMachine.addInstance<CognitoIdentityClient>(client);

  /// Runs [action] and records its result or error under [name].
  Future<void> step(String name, Future<Object?> Function() action) async {
    try {
      final result = await action();
      steps.add({'step': name, 'result': describeOutcome(result)});
    } on Object catch (e) {
      steps.add({'step': name, 'error': describeError(e)});
    }
    // Hub events and log lines that follow from the step arrive in later
    // microtasks and timers.
    await pumpEventQueue();
  }

  /// Closes the plugin and returns everything recorded.
  Future<GoldenRecording> finish() async {
    await pumpEventQueue();
    await hub.cancel();
    await plugin.close();
    await pumpEventQueue();
    AWSLogger().unregisterPlugin(logs);
    Amplify.Hub.close();
    return GoldenRecording(
      storageOps: storage.ops,
      logs: logs.lines,
      hubEvents: hub.events,
      steps: steps,
      writes: storage.writes,
      stored: storage.auth.snapshot(),
    );
  }
}

/// What one [GoldenSession] recorded.
class GoldenRecording {
  const GoldenRecording({
    required this.storageOps,
    required this.logs,
    required this.hubEvents,
    required this.steps,
    required this.writes,
    required this.stored,
  });

  final List<Map<String, Object?>> storageOps;
  final List<Map<String, Object?>> logs;
  final List<Map<String, Object?>> hubEvents;
  final List<Map<String, Object?>> steps;
  final List<Map<String, Object?>> writes;
  final Map<String, String> stored;
}

/// The result of a plugin call as a golden value.
Object? describeOutcome(Object? result) => switch (result) {
  CognitoAuthSession() => {
    'isSignedIn': result.isSignedIn,
    'userSub': describeResult(result.userSubResult),
    'userPoolTokens': describeResult(result.userPoolTokensResult),
    'credentials': describeResult(result.credentialsResult),
    'identityId': describeResult(result.identityIdResult),
  },
  _ => toGoldenValue(result),
};

/// A mock OAuth server whose token endpoint returns the test package's fixed
/// tokens, so stored hosted UI tokens are the same in every run.
final goldenOAuthServer = MockOAuthServer(
  tokenHandler: (request) async {
    final authorize = MockOAuthServer.createTokenHandler();
    final response = await authorize(request);
    if (response.statusCode != 200) return response;
    return http.Response(
      '{"token_type":"bearer","access_token":"${accessToken.raw}",'
      '"refresh_token":"$refreshToken","id_token":"${idToken.raw}",'
      '"expires_in":300,"scope":"profile"}',
      200,
      headers: {'content-type': 'application/json'},
    );
  },
);

/// A hosted UI platform that signs in through [goldenOAuthServer] instead of
/// a browser, and signs out without one.
HostedUiPlatform goldenHostedUiPlatformFactory(
  DependencyManager dependencyManager,
) => MockHostedUiPlatform(
  dependencyManager,
  signIn: (platform, options, provider) async {
    final uri = await platform.getSignInUri(provider: provider);
    final parameters = await goldenOAuthServer.authorize(uri);
    dependencyManager
        .expect<Dispatcher<AuthEvent, AuthState>>()
        .dispatch(HostedUiEvent.exchange(parameters))
        .ignore();
  },
  signOut: (platform, options) async {},
);

/// Answers the identity pool's GetId and GetCredentialsForIdentity with the
/// test package's fixed identity and credentials, and fails any other request.
Future<AWSBaseHttpResponse> identityPoolHttp(
  AWSHttpRequest request,
  bool Function() isCancelled,
) async {
  final target = request.headers.entries
      .firstWhere(
        (header) => header.key.toLowerCase() == 'x-amz-target',
        orElse: () => const MapEntry('', ''),
      )
      .value;
  final body = switch (target) {
    'AWSCognitoIdentityService.GetId' => '{"IdentityId":"$identityId"}',
    'AWSCognitoIdentityService.GetCredentialsForIdentity' =>
      '{"IdentityId":"$identityId","Credentials":{'
          '"AccessKeyId":"$accessKeyId","SecretKey":"$secretAccessKey",'
          '"SessionToken":"$sessionToken",'
          '"Expiration":${expiration.millisecondsSinceEpoch ~/ 1000}}}',
    _ => throw StateError(
      'Unmocked request: ${request.method} ${request.uri} $target',
    ),
  };
  return AWSHttpResponse(
    statusCode: 200,
    headers: const {'Content-Type': 'application/x-amz-json-1.1'},
    body: body.codeUnits,
  );
}
