// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Gate G4: the errors the plugin returns. Records the type, message,
// recovery suggestion and underlying exception of:
//
// - every Cognito service error, returned over HTTP to the plugin's real
//   Cognito clients, so the conversion in `transformSdkException` is
//   recorded where it happens today;
// - the errors the plugin and its state machines raise themselves.

@Timeout(Duration(minutes: 10))
library;

import 'package:amplify_auth_cognito_dart/amplify_auth_cognito_dart.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/credential_store_keys.dart';
import 'package:amplify_auth_cognito_dart/src/flows/hosted_ui/hosted_ui_platform.dart';
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity_provider.dart';
import 'package:amplify_auth_cognito_test/amplify_auth_cognito_test.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:aws_common/testing.dart';
import 'package:test/test.dart';

import 'support/golden_files.dart';
import 'support/harness.dart';
import 'support/platform_differences.dart';
import 'support/recorders.dart';
import 'support/scenarios.dart';

/// The error shapes `transformSdkException` converts, plus one it does not
/// know.
const serviceErrorShapes = [
  'AliasExistsException',
  'CodeDeliveryFailureException',
  'CodeMismatchException',
  'ConcurrentModificationException',
  'DeviceKeyExistsException',
  'EnableSoftwareTokenMFAException',
  'ExpiredCodeException',
  'ExternalServiceException',
  'ForbiddenException',
  'InternalErrorException',
  'InvalidEmailRoleAccessPolicyException',
  'InvalidIdentityPoolConfigurationException',
  'InvalidLambdaResponseException',
  'InvalidParameterException',
  'InvalidPasswordException',
  'InvalidSmsRoleAccessPolicyException',
  'InvalidSmsRoleTrustRelationshipException',
  'InvalidUserPoolConfigurationException',
  'LimitExceededException',
  'MFAMethodNotFoundException',
  'NotAuthorizedException',
  'PasswordHistoryPolicyViolationException',
  'PasswordResetRequiredException',
  'RefreshTokenReuseException',
  'ResourceConflictException',
  'ResourceNotFoundException',
  'SoftwareTokenMFANotFoundException',
  'TooManyFailedAttemptsException',
  'TooManyRequestsException',
  'UnauthorizedException',
  'UnexpectedLambdaException',
  'UnsupportedOperationException',
  'UnsupportedTokenTypeException',
  'UserLambdaValidationException',
  'UserNotConfirmedException',
  'UserNotFoundException',
  'UsernameExistsException',
  'NotAShapeCognitoReturnsException',
];

/// An HTTP handler that answers every request with [shape] as an awsJson1.1
/// error, with [message].
MockRequestHandler serviceError(String shape, String message) =>
    (AWSHttpRequest request, _) => AWSHttpResponse(
      statusCode: 400,
      headers: {
        'Content-Type': 'application/x-amz-json-1.1',
        'X-Amzn-ErrorType': shape,
      },
      body: '{"__type":"$shape","message":"$message"}'.codeUnits,
    );

/// The error cases that are not one service shape.
final otherHttpFailures = <String, MockRequestHandler>{
  'lambda_message_on_unknown_shape': serviceError(
    'NotAShapeCognitoReturnsException',
    'PreAuthentication failed with error Blocked by trigger.',
  ),
  'http_500_without_body': (request, _) =>
      AWSHttpResponse(statusCode: 500, body: const []),
  'network_failure': (request, _) =>
      throw AWSHttpException(request, const FormatException('offline')),
};

Future<Object?> _userPoolCall(MockRequestHandler handler) async {
  final session = await GoldenSession.start(httpHandler: handler);
  await session.configure(mockConfigUserPoolOnly);
  await session.step(
    'signIn',
    () => session.plugin.signIn(
      username: username,
      password: password,
      options: const SignInOptions(
        pluginOptions: CognitoSignInPluginOptions(
          authFlowType: AuthenticationFlowType.userPasswordAuth,
        ),
      ),
    ),
  );
  return (await session.finish()).steps.last;
}

Future<Object?> _signUpCall(MockRequestHandler handler) async {
  final session = await GoldenSession.start(httpHandler: handler);
  await session.configure(mockConfigUserPoolOnly);
  await session.step(
    'signUp',
    () => session.plugin.signUp(username: username, password: password),
  );
  await session.step(
    'confirmSignUp',
    () => session.plugin.confirmSignUp(
      username: username,
      confirmationCode: '123456',
    ),
  );
  return (await session.finish()).steps.sublist(1);
}

Future<Object?> _identityPoolCall(MockRequestHandler handler) async {
  final session = await GoldenSession.start(httpHandler: handler);
  await session.configure();
  await session.step('fetchAuthSession', session.plugin.fetchAuthSession);
  return (await session.finish()).steps.last;
}

/// A plugin error case: a configuration, what to set up, and the call.
class PluginErrorCase {
  const PluginErrorCase(
    this.name,
    this.description,
    this.run, {
    this.config,
    this.seed,
    this.hostedUiPlatformFactory,
  });

  final String name;
  final String description;
  final AmplifyOutputs? config;
  final void Function(RecordingSecureStorage storage)? seed;
  final HostedUiPlatformFactory? hostedUiPlatformFactory;
  final Future<void> Function(GoldenSession session) run;
}

HostedUiPlatformFactory _failingHostedUi(Exception error) =>
    (DependencyManager dependencyManager) => MockHostedUiPlatform(
      dependencyManager,
      signIn: (platform, options, provider) async => throw error,
      signOut: (platform, options) async => throw error,
    );

final pluginErrorCases = <PluginErrorCase>[
  PluginErrorCase(
    'configure_twice',
    'configure after the plugin is configured.',
    (s) => s.configure(),
  ),
  PluginErrorCase(
    'configure_without_config',
    'configure with no outputs.',
    (s) => s.step(
      'configure',
      () =>
          s.plugin.configure(authProviderRepo: AmplifyAuthProviderRepository()),
    ),
  ),
  PluginErrorCase(
    'sign_in_while_signed_in',
    'signIn with a session stored.',
    seed: seedSignedIn,
    (s) => s.step(
      'signIn',
      () => s.plugin.signIn(username: username, password: password),
    ),
  ),
  PluginErrorCase(
    'sign_in_custom_srp_without_password',
    'signIn with CUSTOM_AUTH_WITH_SRP and no password.',
    (s) => s.step(
      'signIn',
      () => s.plugin.signIn(
        username: username,
        options: const SignInOptions(
          pluginOptions: CognitoSignInPluginOptions(
            authFlowType: AuthenticationFlowType.customAuthWithSrp,
          ),
        ),
      ),
    ),
  ),
  PluginErrorCase(
    'sign_in_custom_without_srp_with_password',
    'signIn with CUSTOM_AUTH_WITHOUT_SRP and a password.',
    (s) => s.step(
      'signIn',
      () => s.plugin.signIn(
        username: username,
        password: password,
        options: const SignInOptions(
          pluginOptions: CognitoSignInPluginOptions(
            authFlowType: AuthenticationFlowType.customAuthWithoutSrp,
          ),
        ),
      ),
    ),
  ),
  PluginErrorCase(
    'confirm_sign_in_without_sign_in',
    'confirmSignIn with no sign-in in progress.',
    (s) => s.step(
      'confirmSignIn',
      () => s.plugin.confirmSignIn(confirmationValue: '123456'),
    ),
  ),
  PluginErrorCase(
    'auto_sign_in_without_sign_up',
    'autoSignIn with no sign-up in progress.',
    (s) => s.step('autoSignIn', s.plugin.autoSignIn),
  ),
  PluginErrorCase(
    'signed_out_calls',
    'Calls that need a signed-in user, made while signed out.',
    (s) async {
      await s.step('getCurrentUser', s.plugin.getCurrentUser);
      await s.step('fetchUserAttributes', s.plugin.fetchUserAttributes);
      await s.step('rememberDevice', s.plugin.rememberDevice);
      await s.step('forgetDevice', s.plugin.forgetDevice);
      await s.step('deleteUser', s.plugin.deleteUser);
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  PluginErrorCase(
    'device_not_tracked',
    'rememberDevice while signed in on a device that was never tracked.',
    seed: seedSignedIn,
    (s) => s.step('rememberDevice', s.plugin.rememberDevice),
  ),
  PluginErrorCase(
    'federate_while_signed_in',
    'federateToIdentityPool while signed in to the user pool.',
    seed: seedSignedIn,
    (s) => s.step(
      'federateToIdentityPool',
      () => s.plugin.federateToIdentityPool(
        token: 'federatedToken',
        provider: AuthProvider.google,
      ),
    ),
  ),
  PluginErrorCase(
    'user_pool_only',
    'Identity pool calls with no identity pool configured.',
    config: mockConfigUserPoolOnly,
    (s) async {
      await s.step(
        'clearFederationToIdentityPool',
        s.plugin.clearFederationToIdentityPool,
      );
      await s.step(
        'federateToIdentityPool',
        () => s.plugin.federateToIdentityPool(
          token: 'federatedToken',
          provider: AuthProvider.google,
        ),
      );
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
      await s.step('signInWithWebUI', s.plugin.signInWithWebUI);
    },
  ),
  PluginErrorCase(
    'hosted_ui_cancelled',
    'signInWithWebUI whose browser is closed by the user.',
    hostedUiPlatformFactory: _failingHostedUi(
      const UserCancelledException('The user cancelled the sign-in flow.'),
    ),
    (s) => s.step('signInWithWebUI', s.plugin.signInWithWebUI),
  ),
  PluginErrorCase(
    'hosted_ui_platform_failure',
    'signInWithWebUI whose platform fails with a generic exception.',
    hostedUiPlatformFactory: _failingHostedUi(
      const FormatException('No browser available'),
    ),
    (s) => s.step('signInWithWebUI', s.plugin.signInWithWebUI),
  ),
  PluginErrorCase(
    'hosted_ui_sign_out_failure',
    'signOut of a hosted UI session whose sign-out page fails.',
    seed: (storage) => seedStorage(
      storage,
      hostedUiKeys: goldenHostedUiKeys,
      version: CredentialStoreVersion.v1,
    ),
    hostedUiPlatformFactory: _failingHostedUi(
      const UserCancelledException('The user cancelled the sign-out flow.'),
    ),
    (s) async {
      await useSignOutClients(s);
      await s.step('signOut', s.plugin.signOut);
    },
  ),
  PluginErrorCase(
    'global_sign_out_failure',
    'Global sign-out whose GlobalSignOut call fails.',
    seed: seedSignedIn,
    (s) async {
      s.useUserPool(
        MockCognitoIdentityProviderClient(
          globalSignOut: () async =>
              throw const AuthServiceException('GlobalSignOut failed.'),
          revokeToken: () async => RevokeTokenResponse(),
        ),
      );
      await s.step(
        'signOut',
        () => s.plugin.signOut(
          options: const SignOutOptions(globalSignOut: true),
        ),
      );
    },
  ),
];

Future<Object?> _pluginError(PluginErrorCase errorCase) async {
  final session = await GoldenSession.start(
    seed: errorCase.seed,
    hostedUiPlatformFactory: errorCase.hostedUiPlatformFactory,
  );
  await session.configure(errorCase.config);
  await errorCase.run(session);
  final recording = await session.finish();
  return {'description': errorCase.description, 'steps': recording.steps};
}

void main() {
  late GoldenFiles files;

  setUpAll(() async => files = await GoldenFiles.open());
  tearDownAll(() => files.close());

  group('error goldens', () {
    test('user pool service errors (InitiateAuth)', () async {
      final value = await files.captureStable(() async {
        return {
          for (final shape in serviceErrorShapes)
            shape: await _userPoolCall(serviceError(shape, '$shape message')),
        };
      });
      await files.expectMatches(
        'GoldenErrors/service_errors_user_pool.json',
        value,
      );
    });

    test('user pool service errors (SignUp, ConfirmSignUp)', () async {
      final value = await files.captureStable(() async {
        return {
          for (final shape in serviceErrorShapes)
            shape: await _signUpCall(serviceError(shape, '$shape message')),
        };
      });
      await files.expectMatches(
        'GoldenErrors/service_errors_sign_up.json',
        value,
      );
    });

    test('identity pool service errors (GetId)', () async {
      final value = await files.captureStable(() async {
        return {
          for (final shape in serviceErrorShapes)
            shape: await _identityPoolCall(
              serviceError(shape, '$shape message'),
            ),
        };
      });
      await files.expectMatches(
        'GoldenErrors/service_errors_identity_pool.json',
        value,
      );
    });

    test('HTTP failures that are not a service error', () async {
      final value = await files.captureStable(() async {
        return {
          for (final MapEntry(:key, :value) in otherHttpFailures.entries)
            key: {
              'userPool': await _userPoolCall(value),
              'signUp': await _signUpCall(value),
              'identityPool': await _identityPoolCall(value),
            },
        };
      });
      await files.expectMatches('GoldenErrors/http_failures.json', value);
    }, onPlatform: dart2jsJsonErrors);

    test('plugin errors', () async {
      final value = await files.captureStable(() async {
        return {
          for (final errorCase in pluginErrorCases)
            errorCase.name: await _pluginError(errorCase),
        };
      });
      await files.expectMatches('GoldenErrors/plugin_errors.json', value);
    });
  });
}
