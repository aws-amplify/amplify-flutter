// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Gate G7: how the plugin reads each Gen 1 and Gen 2 configuration in
// `GoldenConfiguration/inputs/`. For each input it records which format
// parsed it, the resulting auth outputs, the outcome of `configure`, and what
// the plugin derives from it: the InitiateAuth request of a default sign-in,
// the hosted UI sign-in URL, and a guest session fetch.

@Timeout(Duration(minutes: 10))
library;

import 'dart:async';
import 'dart:convert';

import 'package:amplify_auth_cognito_test/amplify_auth_cognito_test.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:test/test.dart';

import 'support/golden_files.dart';
import 'support/harness.dart';
import 'support/normalise.dart';
import 'support/recorders.dart';

/// The input files, without `.json`.
const inputs = [
  'gen2_full',
  'gen2_user_pool_only',
  'gen2_identity_pool_only',
  'gen2_user_pool_endpoint_and_secret',
  'gen2_oauth_token_response',
  'gen2_mfa_required_totp',
  'gen2_no_auth',
  'gen1_full',
  'gen1_user_pool_only',
  'gen1_identity_pool_only',
  'gen1_custom_auth',
  'gen1_user_password_auth',
  'gen1_endpoint_and_secret',
  'invalid_neither_format',
];

/// Parses [json] as `Amplify.configure` does: as Gen 2 outputs, and failing
/// that as a Gen 1 configuration.
(String, AmplifyOutputs) _parse(Map<String, Object?> json) {
  try {
    return ('gen2', AmplifyOutputs.fromJson(json));
  } on Object {
    return ('gen1', AmplifyConfig.fromJson(json).toAmplifyOutputs());
  }
}

Future<Object?> _read(GoldenFiles files, String input) async {
  final source = await files.read('GoldenConfiguration/inputs/$input.json');
  if (source == null) {
    fail('Missing configuration input $input.json');
  }
  final String parsedBy;
  final AmplifyOutputs outputs;
  try {
    (parsedBy, outputs) = _parse(jsonDecode(source) as Map<String, Object?>);
  } on Object catch (e) {
    return {'parseError': describeError(e)};
  }

  final uncaught = <Object?>[];
  final record = <String, Object?>{
    'parsedBy': parsedBy,
    'authOutputs': toGoldenValue(outputs.auth?.toJson()),
  };
  await runZonedGuarded(() async {
    final signInUris = <String>[];
    final requests = <Object?>[];
    final session = await GoldenSession.start(
      hostedUiPlatformFactory: (DependencyManager dependencyManager) =>
          MockHostedUiPlatform(
            dependencyManager,
            signIn: (platform, options, provider) async {
              final uri = await platform.getSignInUri(provider: provider);
              signInUris.add(normaliseText(uri.toString()));
              throw const UserCancelledException('Recorded the URL.');
            },
            signOut: (platform, options) async {},
          ),
    );
    await session.configure(outputs);
    if (outputs.auth?.userPoolClientId != null) {
      session.useUserPool(
        MockCognitoIdentityProviderClient(
          initiateAuth: (request) async {
            requests.add({
              'authFlow': request.authFlow.value,
              'clientId': request.clientId,
              'authParameterKeys': request.authParameters?.keys.toList()
                ?..sort(),
              'secretHash': ?request.authParameters?['SECRET_HASH'],
            });
            throw const AuthNotAuthorizedException('Recorded the request.');
          },
        ),
      );
      await session.step(
        'signIn',
        () => session.plugin.signIn(username: username, password: password),
      );
    }
    if (outputs.auth?.oauth != null) {
      await session.step('signInWithWebUI', session.plugin.signInWithWebUI);
    }
    await session.step('fetchAuthSession', session.plugin.fetchAuthSession);
    final recording = await session.finish();
    record
      ..['steps'] = recording.steps
      ..['initiateAuthRequests'] = requests
      ..['hostedUiSignInUrls'] = signInUris
      ..['storageOps'] = recording.storageOps;
  }, (error, _) => uncaught.add(describeError(error)));
  // An error the state machine does not handle reaches the zone rather than
  // the caller; record it.
  await pumpEventQueue();
  record['uncaughtErrors'] = uncaught;
  return record;
}

void main() {
  late GoldenFiles files;

  setUpAll(() async => files = await GoldenFiles.open());
  tearDownAll(() => files.close());

  group('configuration goldens', () {
    for (final input in inputs) {
      test(input, () async {
        final value = await files.captureStable(() => _read(files, input));
        await files.expectMatches('GoldenConfiguration/$input.json', value);
      });
    }
  });
}
