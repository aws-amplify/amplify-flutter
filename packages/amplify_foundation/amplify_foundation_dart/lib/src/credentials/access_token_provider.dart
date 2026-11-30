// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/src/credentials/credentials_exception.dart';
import 'package:meta/meta.dart';

/// {@template amplify_foundation_dart.access_token_provider}
/// A provider for user pool access tokens.
///
/// The token counterpart of `AWSCredentialsProvider`. Failures are thrown as
/// [CredentialsException].
/// {@endtemplate}
@experimental
abstract interface class AccessTokenProvider {
  /// Returns a currently valid access token.
  Future<String> accessToken();
}
