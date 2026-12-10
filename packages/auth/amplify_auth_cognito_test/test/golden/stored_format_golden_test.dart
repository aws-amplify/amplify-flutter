// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Gate G2: the stored format. Records the value the plugin writes to every
// key in every flow, the JSON it stores for every kind of identity provider
// and for the web UI options, and how it reads values in the formats earlier
// releases wrote.

@Timeout(Duration(minutes: 10))
library;

import 'package:amplify_auth_cognito_dart/amplify_auth_cognito_dart.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/cognito_keys.dart';
import 'package:amplify_auth_cognito_dart/src/credentials/credential_store_keys.dart';
import 'package:amplify_auth_cognito_test/amplify_auth_cognito_test.dart';
import 'package:amplify_core/amplify_core.dart';
import 'package:test/test.dart';

import 'support/golden_files.dart';
import 'support/harness.dart';
import 'support/platform_differences.dart';
import 'support/recorders.dart';
import 'support/scenarios.dart';

/// Every kind of [AuthProvider]. OIDC stores its issuer as the identity pool
/// provider name.
const providers = {
  'cognito': AuthProvider.cognito,
  'google': AuthProvider.google,
  'facebook': AuthProvider.facebook,
  'amazon': AuthProvider.amazon,
  'apple': AuthProvider.apple,
  'oidc': AuthProvider.oidc('oidcProvider', 'issuer.example.com'),
  'saml': AuthProvider.saml('samlProvider'),
  'saml_with_arn': AuthProvider.saml(
    'samlProvider',
    'arn:aws:iam::123456789012:saml-provider/samlProvider',
  ),
  'custom': AuthProvider.custom('customProvider'),
};

/// Web UI options, from the defaults to every field set.
const webUiOptions = {
  'default': CognitoSignInWithWebUIPluginOptions(),
  'private_session': CognitoSignInWithWebUIPluginOptions(
    isPreferPrivateSession: true,
  ),
  'every_field': CognitoSignInWithWebUIPluginOptions(
    isPreferPrivateSession: true,
    browserPackageName: 'com.example.browser',
    nonce: 'fixed-nonce',
    language: 'en',
    loginHint: 'user@example.com',
    prompt: [
      CognitoSignInWithWebUIPrompt.none,
      CognitoSignInWithWebUIPrompt.login,
      CognitoSignInWithWebUIPrompt.consent,
      CognitoSignInWithWebUIPrompt.selectAccount,
    ],
    resource: 'https://resource.example.com',
  ),
};

String _hostedUiKey(HostedUiKey key) => goldenHostedUiKeys[key];

/// The values a hosted UI sign-in with [provider] and [options] writes.
Future<Object?> _hostedUiWrites({
  AuthProvider? provider,
  CognitoSignInWithWebUIPluginOptions options =
      const CognitoSignInWithWebUIPluginOptions(),
}) async {
  final session = await GoldenSession.start();
  await session.configure();
  session.useIdentityPool(goldenIdentityPool());
  await session.step(
    'signInWithWebUI',
    () => session.plugin.signInWithWebUI(
      provider: provider,
      options: SignInWithWebUIOptions(pluginOptions: options),
    ),
  );
  await session.step('getCurrentUser', session.plugin.getCurrentUser);
  final recording = await session.finish();
  return {
    'providerWrites': [
      for (final write in recording.writes)
        if (write['key'] == _hostedUiKey(HostedUiKey.provider)) write['value'],
    ],
    'optionsWrites': [
      for (final write in recording.writes)
        if (write['key'] == _hostedUiKey(HostedUiKey.options)) write['value'],
    ],
    'steps': recording.steps,
  };
}

/// The values federating with [provider] writes.
Future<Object?> _federationWrites(AuthProvider provider) async {
  final session = await GoldenSession.start();
  await session.configure();
  session.useIdentityPool(goldenIdentityPool());
  await session.step(
    'federateToIdentityPool',
    () => session.plugin.federateToIdentityPool(
      token: 'federatedToken',
      provider: provider,
    ),
  );
  final recording = await session.finish();
  final providerKey = goldenIdentityPoolKeys[CognitoIdentityPoolKey.provider];
  return {
    'providerWrites': [
      for (final write in recording.writes)
        if (write['key'] == providerKey) write['value'],
    ],
    'steps': recording.steps,
  };
}

/// A stored value in the format of an earlier release, and how it reads.
class DecodeCase {
  const DecodeCase(this.name, this.description, this.seed);

  final String name;
  final String description;
  final void Function(RecordingSecureStorage storage) seed;
}

String _userPoolKey(CognitoUserPoolKey key) => goldenUserPoolKeys[key];

final decodeCases = <DecodeCase>[
  DecodeCase(
    'v1_tokens_without_username_or_flow',
    'A v1 user pool session with only the three tokens, as releases before '
        'sign-in details wrote it.',
    (storage) => seedStorage(
      storage,
      userPoolKeys: goldenUserPoolKeys,
      version: CredentialStoreVersion.v1,
    ),
  ),
  DecodeCase(
    'v1_tokens_with_username_and_flow',
    'A v1 user pool session with username and USER_SRP_AUTH flow type.',
    (storage) {
      seedStorage(
        storage,
        userPoolKeys: goldenUserPoolKeys,
        identityPoolKeys: goldenIdentityPoolKeys,
        version: CredentialStoreVersion.v1,
      );
      storage
        ..seed(_userPoolKey(CognitoUserPoolKey.username), username)
        ..seed(_userPoolKey(CognitoUserPoolKey.authFlowType), 'USER_SRP_AUTH');
    },
  ),
  for (final (name, json) in [
    ('provider_current', '{"name":"google","identityPoolProvider":null}'),
    ('provider_without_identity_pool_provider', '{"name":"google"}'),
    (
      'provider_oidc',
      '{"name":"oidcProvider","identityPoolProvider":"issuer.example.com"}',
    ),
    ('provider_saml', '{"name":"samlProvider","identityPoolProvider":null}'),
  ])
    DecodeCase(
      'hosted_ui_$name',
      'A v1 hosted UI session whose provider is stored as $json.',
      (storage) {
        seedStorage(
          storage,
          hostedUiKeys: goldenHostedUiKeys,
          version: CredentialStoreVersion.v1,
        );
        storage.seed(_hostedUiKey(HostedUiKey.provider), json);
      },
    ),
  DecodeCase(
    'hosted_ui_without_provider',
    'A v1 hosted UI session with no provider key.',
    (storage) => seedStorage(
      storage,
      hostedUiKeys: goldenHostedUiKeys,
      version: CredentialStoreVersion.v1,
    ),
  ),
  DecodeCase(
    'hosted_ui_with_removed_nonce_key',
    'A v1 hosted UI session that still holds the hosted UI nonce key, which '
        'releases before the nonce check was removed wrote.',
    (storage) {
      seedStorage(
        storage,
        hostedUiKeys: goldenHostedUiKeys,
        version: CredentialStoreVersion.v1,
      );
      storage.seed('${mockConfig.auth!.userPoolClientId}.hostedUi.nonce', 'n');
    },
  ),
  DecodeCase(
    'federated',
    'A v1 federated session: identity pool credentials, provider and token.',
    (storage) {
      seedStorage(
        storage,
        identityPoolKeys: goldenIdentityPoolKeys,
        version: CredentialStoreVersion.v1,
      );
      storage
        ..seed(
          goldenIdentityPoolKeys[CognitoIdentityPoolKey.provider],
          '{"name":"facebook","identityPoolProvider":null}',
        )
        ..seed(
          goldenIdentityPoolKeys[CognitoIdentityPoolKey.idToken],
          'federatedToken',
        );
    },
  ),
  DecodeCase('device_remembered', 'Device secrets with a remembered status.', (
    storage,
  ) {
    seedStorage(
      storage,
      userPoolKeys: goldenUserPoolKeys,
      deviceKeys: goldenDeviceKeys,
      version: CredentialStoreVersion.v1,
    );
    storage.seed(goldenDeviceKeys[CognitoDeviceKey.deviceStatus], 'remembered');
  }),
];

/// Web UI options as earlier releases stored them, read back on sign-out.
const storedOptions = {
  'before_browser_package_name': '{"isPreferPrivateSession":true}',
  'before_oidc_parameters':
      '{"isPreferPrivateSession":false,"browserPackageName":"com.example"}',
  'current_every_field':
      '{"isPreferPrivateSession":true,"browserPackageName":"com.example",'
      '"nonce":"n","language":"en","loginHint":"h",'
      '"prompt":["login","consent"],"resource":"r"}',
};

Future<Object?> _decode(DecodeCase decodeCase) async {
  final session = await GoldenSession.start(seed: decodeCase.seed);
  await session.configure();
  session.useIdentityPool(goldenIdentityPool());
  await session.step(
    'loadCredentials',
    () => session.stateMachine.loadCredentials(),
  );
  await session.step('getCurrentUser', session.plugin.getCurrentUser);
  final recording = await session.finish();
  return {
    'description': decodeCase.description,
    'steps': recording.steps,
    'storedAfter': recording.stored,
  };
}

Future<Object?> _decodeOptions(String json) async {
  final received = <Object?>[];
  final session = await GoldenSession.start(
    seed: (storage) {
      seedStorage(
        storage,
        hostedUiKeys: goldenHostedUiKeys,
        version: CredentialStoreVersion.v1,
      );
      storage.seed(_hostedUiKey(HostedUiKey.options), json);
    },
    hostedUiPlatformFactory: (DependencyManager dependencyManager) =>
        MockHostedUiPlatform(
          dependencyManager,
          signIn: (platform, options, provider) async {},
          signOut: (platform, options) async => received.add({
            ...options.toJson(),
            'isPreferPrivateSession': options.isPreferPrivateSession,
          }),
        ),
  );
  await session.configure();
  await useSignOutClients(session);
  await session.step('signOut', session.plugin.signOut);
  final recording = await session.finish();
  return {
    'stored': json,
    'optionsGivenToSignOut': received,
    'steps': recording.steps,
  };
}

void main() {
  late GoldenFiles files;

  setUpAll(() async => files = await GoldenFiles.open());
  tearDownAll(() => files.close());

  group('stored format goldens', () {
    for (final scenario in flowScenarios) {
      test('writes: ${scenario.name}', () async {
        final writes = await files.captureStable(() async {
          final recording = await scenario.record();
          return {
            'scenario': scenario.name,
            'description': scenario.description,
            'writes': recording.writes,
            'storedAfter': recording.stored,
          };
        });
        await files.expectMatches(
          'GoldenStoredFormat/writes/${scenario.name}.json',
          writes,
        );
      });
    }

    test('provider JSON', () async {
      final value = await files.captureStable(() async {
        return {
          for (final MapEntry(:key, :value) in providers.entries)
            key: {
              'hostedUi': await _hostedUiWrites(provider: value),
              'federation': await _federationWrites(value),
            },
          'hostedUi_none': await _hostedUiWrites(),
        };
      });
      await files.expectMatches('GoldenStoredFormat/provider_json.json', value);
    });

    test('web UI options JSON', () async {
      final value = await files.captureStable(() async {
        return {
          for (final MapEntry(:key, :value) in webUiOptions.entries)
            key: await _hostedUiWrites(options: value),
        };
      });
      await files.expectMatches(
        'GoldenStoredFormat/web_ui_options_json.json',
        value,
      );
    });

    test('decoding earlier formats', () async {
      final value = await files.captureStable(() async {
        return {
          for (final decodeCase in decodeCases)
            decodeCase.name: await _decode(decodeCase),
        };
      });
      await files.expectMatches(
        'GoldenStoredFormat/decode_earlier_formats.json',
        value,
      );
    });

    test('decoding earlier web UI options', () async {
      final value = await files.captureStable(() async {
        return {
          for (final MapEntry(:key, :value) in storedOptions.entries)
            key: await _decodeOptions(value),
        };
      });
      await files.expectMatches(
        'GoldenStoredFormat/decode_web_ui_options.json',
        value,
      );
    }, onPlatform: browserHostedUiSignOut);
  });
}
