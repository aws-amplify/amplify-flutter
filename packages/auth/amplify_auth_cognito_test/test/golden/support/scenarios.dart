// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// The flows recorded in GoldenStorageOps, GoldenLogs and GoldenHubEvents.
library;

import 'package:amplify_auth_cognito_dart/amplify_auth_cognito_dart.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/cognito_keys.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/credential_store_keys.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/legacy_credential_provider.dart';
import 'package:amplify_auth_cognito_dart/src/flows/constants.dart';
import 'package:amplify_auth_cognito_dart/src/flows/hosted_ui/hosted_ui_platform.dart';
import 'package:amplify_auth_cognito_dart/src/jwt/jwt.dart';
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity.dart'
    as identity;
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity_provider.dart';
import 'package:amplify_auth_cognito_dart/src/state/state.dart';
import 'package:amplify_auth_cognito_test/amplify_auth_cognito_test.dart';
import 'package:amplify_core/amplify_core.dart';

import '../../flows/srp/srp_helper_test.dart';
import 'harness.dart';
import 'recorders.dart';

/// A recorded flow.
class FlowScenario {
  const FlowScenario(
    this.name,
    this.description,
    this.run, {
    this.seed,
    this.legacyCredentialProvider,
    this.hostedUiPlatformFactory,
  });

  /// The file name of the scenario's golden files.
  final String name;

  /// What the scenario does.
  final String description;

  /// Fills storage before the plugin starts.
  final void Function(RecordingSecureStorage storage)? seed;

  /// Creates the legacy credential provider, for legacy migration.
  final LegacyCredentialProvider Function()? legacyCredentialProvider;

  /// The hosted UI platform, when not [goldenHostedUiPlatformFactory].
  final HostedUiPlatformFactory? hostedUiPlatformFactory;

  /// The plugin calls.
  final Future<void> Function(GoldenSession session) run;

  /// Runs the scenario once and returns what it recorded.
  Future<GoldenRecording> record() async {
    final session = await GoldenSession.start(
      seed: seed,
      legacyCredentialProvider: legacyCredentialProvider?.call(),
      hostedUiPlatformFactory: hostedUiPlatformFactory,
    );
    await run(session);
    return session.finish();
  }
}

final goldenUserPoolKeys = CognitoUserPoolKeys(
  mockConfig.auth!.userPoolClientId!,
);
final goldenIdentityPoolKeys = CognitoIdentityPoolKeys(
  mockConfig.auth!.identityPoolId!,
);
final goldenHostedUiKeys = HostedUiKeys(mockConfig.auth!.userPoolClientId!);
final goldenDeviceKeys = CognitoDeviceKeys(
  mockConfig.auth!.userPoolClientId!,
  username,
);

/// An access token that expired in 2000, so the next session fetch refreshes.
final expiredAccessToken = JsonWebToken(
  header: const JsonWebHeader(algorithm: Algorithm.hmacSha256),
  claims: JsonWebClaims(
    subject: userSub,
    expiration: DateTime.utc(2000),
    customClaims: const {'username': username},
  ),
  signature: const [],
);

/// A refreshed access token, different from the seeded one.
final refreshedAccessToken = JsonWebToken(
  header: const JsonWebHeader(algorithm: Algorithm.hmacSha256),
  claims: JsonWebClaims(
    subject: userSub,
    expiration: DateTime.utc(2100, 6),
    customClaims: const {'username': username},
  ),
  signature: const [],
);

void seedSignedIn(RecordingSecureStorage storage) => seedStorage(
  storage,
  userPoolKeys: goldenUserPoolKeys,
  identityPoolKeys: goldenIdentityPoolKeys,
  version: CredentialStoreVersion.v1,
);

void _seedExpired(RecordingSecureStorage storage) {
  seedSignedIn(storage);
  storage.seed(
    goldenUserPoolKeys[CognitoUserPoolKey.accessToken],
    expiredAccessToken.raw,
  );
}

void _seedWithDevice(RecordingSecureStorage storage) {
  seedSignedIn(storage);
  seedStorage(storage, deviceKeys: goldenDeviceKeys);
}

/// The identity pool returning fixed credentials.
MockCognitoIdentityClient goldenIdentityPool() => MockCognitoIdentityClient(
  getId: () async => identity.GetIdResponse(identityId: identityId),
  getCredentialsForIdentity: () async =>
      identity.GetCredentialsForIdentityResponse(
        identityId: identityId,
        credentials: identity.Credentials(
          accessKeyId: accessKeyId,
          secretKey: secretAccessKey,
          sessionToken: sessionToken,
          expiration: expiration,
        ),
      ),
);

AuthenticationResultType goldenTokens({NewDeviceMetadataType? device}) =>
    AuthenticationResultType(
      accessToken: accessToken.raw,
      refreshToken: refreshToken,
      idToken: idToken.raw,
      newDeviceMetadata: device,
    );

Map<String, String> get _srpChallenge => {
  CognitoConstants.challengeParamUsername: username,
  CognitoConstants.challengeParamUserIdForSrp: username,
  CognitoConstants.challengeParamSecretBlock: secretBlock,
  CognitoConstants.challengeParamSalt: salt,
  CognitoConstants.challengeParamSrpB: publicB,
};

Future<void> _signInSrp(
  GoldenSession session, {
  NewDeviceMetadataType? device,
}) async {
  session
    ..useUserPool(
      MockCognitoIdentityProviderClient(
        initiateAuth: (_) async => InitiateAuthResponse(
          challengeName: ChallengeNameType.passwordVerifier,
          challengeParameters: _srpChallenge,
        ),
        respondToAuthChallenge: (_) async => RespondToAuthChallengeResponse(
          authenticationResult: goldenTokens(device: device),
        ),
        confirmDevice: () async => ConfirmDeviceResponse(),
      ),
    )
    ..useIdentityPool(goldenIdentityPool());
  await session.step(
    'signIn',
    () => session.plugin.signIn(username: username, password: srpPassword),
  );
}

Future<void> useSignOutClients(GoldenSession session) async {
  session.useUserPool(
    MockCognitoIdentityProviderClient(
      globalSignOut: () async => GlobalSignOutResponse(),
      revokeToken: () async => RevokeTokenResponse(),
    ),
  );
}

/// Every flow scenario, in file order.
final flowScenarios = <FlowScenario>[
  FlowScenario(
    'configure_fresh',
    'Configure with nothing stored.',
    (s) => s.configure(),
  ),
  FlowScenario(
    'configure_signed_in',
    'Configure with a v1 user pool and identity pool session stored, then '
        'fetch the session.',
    seed: seedSignedIn,
    (s) async {
      await s.configure();
      s.useIdentityPool(goldenIdentityPool());
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  FlowScenario(
    'sign_in_srp',
    'USER_SRP_AUTH sign-in: InitiateAuth returns PASSWORD_VERIFIER, '
        'RespondToAuthChallenge returns tokens.',
    (s) async {
      await s.configure();
      await _signInSrp(s);
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  FlowScenario(
    'sign_in_srp_new_device',
    'USER_SRP_AUTH sign-in that returns new device metadata, so the plugin '
        'confirms the device and stores its secrets.',
    (s) async {
      await s.configure();
      await _signInSrp(
        s,
        device: NewDeviceMetadataType(
          deviceKey: deviceKey,
          deviceGroupKey: deviceGroupKey,
        ),
      );
    },
  ),
  FlowScenario('sign_in_user_password', 'USER_PASSWORD_AUTH sign-in.', (
    s,
  ) async {
    await s.configure();
    s
      ..useUserPool(
        MockCognitoIdentityProviderClient(
          initiateAuth: (_) async =>
              InitiateAuthResponse(authenticationResult: goldenTokens()),
        ),
      )
      ..useIdentityPool(goldenIdentityPool());
    await s.step(
      'signIn',
      () => s.plugin.signIn(
        username: username,
        password: password,
        options: const SignInOptions(
          pluginOptions: CognitoSignInPluginOptions(
            authFlowType: AuthenticationFlowType.userPasswordAuth,
          ),
        ),
      ),
    );
  }),
  FlowScenario(
    'sign_in_custom_auth',
    'CUSTOM_AUTH without SRP: one custom challenge, answered with '
        'confirmSignIn.',
    (s) async {
      await s.configure();
      s
        ..useUserPool(
          MockCognitoIdentityProviderClient(
            initiateAuth: (_) async => InitiateAuthResponse(
              challengeName: ChallengeNameType.customChallenge,
              challengeParameters: const {'question': 'answer?'},
              session: 'customSession',
            ),
            respondToAuthChallenge: (_) async => RespondToAuthChallengeResponse(
              authenticationResult: goldenTokens(),
            ),
          ),
        )
        ..useIdentityPool(goldenIdentityPool());
      await s.step(
        'signIn',
        () => s.plugin.signIn(
          username: username,
          options: const SignInOptions(
            pluginOptions: CognitoSignInPluginOptions(
              authFlowType: AuthenticationFlowType.customAuthWithoutSrp,
            ),
          ),
        ),
      );
      await s.step(
        'confirmSignIn',
        () => s.plugin.confirmSignIn(confirmationValue: 'answer'),
      );
    },
  ),
  FlowScenario(
    'sign_in_sms_mfa',
    'USER_PASSWORD_AUTH sign-in that stops on SMS_MFA, answered with '
        'confirmSignIn.',
    (s) async {
      await s.configure();
      s
        ..useUserPool(
          MockCognitoIdentityProviderClient(
            initiateAuth: (_) async => InitiateAuthResponse(
              challengeName: ChallengeNameType.smsMfa,
              challengeParameters: const {
                'CODE_DELIVERY_DELIVERY_MEDIUM': 'SMS',
                'CODE_DELIVERY_DESTINATION': '+1******1234',
              },
              session: 'mfaSession',
            ),
            respondToAuthChallenge: (_) async => RespondToAuthChallengeResponse(
              authenticationResult: goldenTokens(),
            ),
            getUser: () async => GetUserResponse(
              username: username,
              userAttributes: const [],
              mfaOptions: const [],
              userMfaSettingList: const ['SMS_MFA'],
              preferredMfaSetting: 'SMS_MFA',
            ),
            setUserMfaPreference: () async => SetUserMfaPreferenceResponse(),
          ),
        )
        ..useIdentityPool(goldenIdentityPool());
      await s.step(
        'signIn',
        () => s.plugin.signIn(
          username: username,
          password: password,
          options: const SignInOptions(
            pluginOptions: CognitoSignInPluginOptions(
              authFlowType: AuthenticationFlowType.userPasswordAuth,
            ),
          ),
        ),
      );
      await s.step(
        'confirmSignIn',
        () => s.plugin.confirmSignIn(confirmationValue: '123456'),
      );
    },
  ),
  FlowScenario(
    'fetch_auth_session_guest',
    'fetchAuthSession while signed out: guest credentials from the identity '
        'pool.',
    (s) async {
      await s.configure();
      s.useIdentityPool(goldenIdentityPool());
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  FlowScenario(
    'refresh',
    'fetchAuthSession with an expired access token: the tokens are '
        'refreshed and stored.',
    seed: _seedExpired,
    (s) async {
      await s.configure();
      s
        ..useUserPool(
          MockCognitoIdentityProviderClient(
            getTokensFromRefreshToken: () async =>
                GetTokensFromRefreshTokenResponse(
                  authenticationResult: AuthenticationResultType(
                    accessToken: refreshedAccessToken.raw,
                    idToken: idToken.raw,
                  ),
                ),
          ),
        )
        ..useIdentityPool(goldenIdentityPool());
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  FlowScenario(
    'refresh_refused',
    'fetchAuthSession with an expired access token whose refresh is refused '
        'as not authorized: the keys are deleted and sessionExpired is sent.',
    seed: _seedExpired,
    (s) async {
      await s.configure();
      s
        ..useUserPool(
          MockCognitoIdentityProviderClient(
            getTokensFromRefreshToken: () async =>
                throw const AuthNotAuthorizedException(
                  'Refresh Token has expired.',
                ),
          ),
        )
        ..useIdentityPool(goldenIdentityPool());
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
      await s.step('getCurrentUser', s.plugin.getCurrentUser);
    },
  ),
  FlowScenario(
    'hosted_ui_sign_in_sign_out',
    'Hosted UI sign-in with Google and every web UI option, then sign-out, '
        'which also shows the hosted UI sign-out page.',
    (s) async {
      await s.configure();
      s.useIdentityPool(goldenIdentityPool());
      await s.step(
        'signInWithWebUI',
        () => s.plugin.signInWithWebUI(
          provider: AuthProvider.google,
          options: const SignInWithWebUIOptions(
            pluginOptions: CognitoSignInWithWebUIPluginOptions(
              isPreferPrivateSession: true,
              browserPackageName: 'com.example.browser',
              nonce: 'fixed-nonce',
              language: 'en',
              loginHint: 'user@example.com',
              prompt: [CognitoSignInWithWebUIPrompt.login],
              resource: 'https://resource.example.com',
            ),
          ),
        ),
      );
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
      await useSignOutClients(s);
      await s.step('signOut', s.plugin.signOut);
    },
  ),
  FlowScenario(
    'sign_out_global',
    'Global sign-out of a stored session: GlobalSignOut and RevokeToken '
        'succeed.',
    seed: seedSignedIn,
    (s) async {
      await s.configure();
      await useSignOutClients(s);
      await s.step(
        'signOut',
        () => s.plugin.signOut(
          options: const SignOutOptions(globalSignOut: true),
        ),
      );
    },
  ),
  FlowScenario(
    'sign_out_partial',
    'Sign-out whose RevokeToken fails: a partial sign-out.',
    seed: seedSignedIn,
    (s) async {
      await s.configure();
      s.useUserPool(
        MockCognitoIdentityProviderClient(
          revokeToken: () async =>
              throw const AuthServiceException('RevokeToken failed.'),
        ),
      );
      await s.step('signOut', s.plugin.signOut);
    },
  ),
  FlowScenario(
    'federation',
    'federateToIdentityPool with a Facebook token, fetchAuthSession, then '
        'clearFederationToIdentityPool.',
    (s) async {
      await s.configure();
      s.useIdentityPool(goldenIdentityPool());
      await s.step(
        'federateToIdentityPool',
        () => s.plugin.federateToIdentityPool(
          token: 'federatedToken',
          provider: AuthProvider.facebook,
        ),
      );
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
      await s.step(
        'clearFederationToIdentityPool',
        s.plugin.clearFederationToIdentityPool,
      );
    },
  ),
  FlowScenario(
    'remember_forget_device',
    'rememberDevice, then forgetDevice, for a tracked device.',
    seed: _seedWithDevice,
    (s) async {
      await s.configure();
      s.useUserPool(
        MockCognitoIdentityProviderClient(
          updateDeviceStatus: () async => UpdateDeviceStatusResponse(),
          forgetDevice: () async {},
        ),
      );
      await s.step('rememberDevice', s.plugin.rememberDevice);
      await s.step('forgetDevice', s.plugin.forgetDevice);
    },
  ),
  FlowScenario(
    'legacy_migration',
    'Configure with no version key and a session held by the legacy native '
        'SDK: the session moves into the plugin keys.',
    legacyCredentialProvider: () => MockLegacyCredentialProvider(
      initialData: CredentialStoreData(
        userPoolTokens: userPoolTokens,
        identityId: identityId,
        awsCredentials: awsCredentials,
      ),
    ),
    (s) async {
      await s.configure();
      s.useIdentityPool(goldenIdentityPool());
      await s.step('fetchAuthSession', s.plugin.fetchAuthSession);
    },
  ),
  FlowScenario(
    'delete_user',
    'deleteUser of a stored session.',
    seed: seedSignedIn,
    (s) async {
      await s.configure();
      s.useUserPool(
        MockCognitoIdentityProviderClient(
          deleteUser: () async {},
          globalSignOut: () async => GlobalSignOutResponse(),
          revokeToken: () async => RevokeTokenResponse(),
        ),
      );
      await s.step('deleteUser', s.plugin.deleteUser);
    },
  ),
  FlowScenario(
    'stored_hosted_ui_session',
    'Configure with a stored hosted UI session and provider, then '
        'getCurrentUser.',
    seed: (storage) {
      seedStorage(
        storage,
        hostedUiKeys: goldenHostedUiKeys,
        identityPoolKeys: goldenIdentityPoolKeys,
        version: CredentialStoreVersion.v1,
      );
      storage.seed(
        goldenHostedUiKeys[HostedUiKey.provider],
        '{"name":"google","identityPoolProvider":null}',
      );
    },
    (s) async {
      await s.configure();
      await s.step('getCurrentUser', s.plugin.getCurrentUser);
    },
  ),
];
