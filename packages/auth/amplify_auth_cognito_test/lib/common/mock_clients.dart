// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity.dart';
import 'package:amplify_auth_cognito_dart/src/sdk/cognito_identity_provider.dart';
import 'package:aws_common/aws_common.dart';
import 'package:smithy/src/operation.dart';

SmithyOperation<T> mockSmithyOperation<T>(FutureOr<T> Function() fn) =>
    SmithyOperation(
      CancelableOperation.fromFuture(Future.value(fn())),
      operationName: '',
      requestProgress: const Stream.empty(),
      responseProgress: const Stream.empty(),
    );

SmithyOperation<T> _mockIfProvided<T>(FutureOr<T> Function()? fn) {
  if (fn == null) {
    throw UnimplementedError();
  }
  return mockSmithyOperation(fn);
}

class MockCognitoIdentityProviderClient
    implements CognitoIdentityProviderClient {
  MockCognitoIdentityProviderClient({
    this._associateSoftwareToken,
    this._changePassword,
    this._confirmDevice,
    this._confirmForgotPassword,
    this._confirmSignUp,
    this._deleteUser,
    this._forgetDevice,
    this._forgotPassword,
    this._getDevice,
    this._getUser,
    this._getUserAttributeVerificationCode,
    this._globalSignOut,
    this._initiateAuth,
    this._listDevices,
    this._resendConfirmationCode,
    this._respondToAuthChallenge,
    this._revokeToken,
    this._signUp,
    this._updateDeviceStatus,
    this._updateUserAttributes,
    this._verifySoftwareToken,
    this._verifyUserAttribute,
    this._setUserMfaPreference,
    this._getTokensFromRefreshToken,
    this._getTokensFromRefreshTokenWithRequest,
  });

  final Future<AssociateSoftwareTokenResponse> Function()?
  _associateSoftwareToken;
  final Future<ChangePasswordResponse> Function()? _changePassword;
  final Future<ConfirmDeviceResponse> Function()? _confirmDevice;
  final Future<ConfirmForgotPasswordResponse> Function()?
  _confirmForgotPassword;
  final Future<ConfirmSignUpResponse> Function()? _confirmSignUp;
  final Future<void> Function()? _deleteUser;
  final Future<void> Function()? _forgetDevice;
  final Future<ForgotPasswordResponse> Function()? _forgotPassword;
  final Future<GetDeviceResponse> Function()? _getDevice;
  final Future<GetUserResponse> Function()? _getUser;
  final Future<GetUserAttributeVerificationCodeResponse> Function()?
  _getUserAttributeVerificationCode;
  final Future<GlobalSignOutResponse> Function()? _globalSignOut;
  final Future<InitiateAuthResponse> Function(InitiateAuthRequest)?
  _initiateAuth;
  final Future<ListDevicesResponse> Function()? _listDevices;
  final Future<ResendConfirmationCodeResponse> Function()?
  _resendConfirmationCode;
  final Future<RespondToAuthChallengeResponse> Function(
    RespondToAuthChallengeRequest,
  )?
  _respondToAuthChallenge;
  final Future<RevokeTokenResponse> Function()? _revokeToken;
  final Future<SignUpResponse> Function()? _signUp;
  final Future<UpdateDeviceStatusResponse> Function()? _updateDeviceStatus;
  final Future<UpdateUserAttributesResponse> Function()? _updateUserAttributes;
  final Future<VerifySoftwareTokenResponse> Function()? _verifySoftwareToken;
  final Future<VerifyUserAttributeResponse> Function()? _verifyUserAttribute;
  final Future<SetUserMfaPreferenceResponse> Function()? _setUserMfaPreference;
  final Future<GetTokensFromRefreshTokenResponse> Function()?
  _getTokensFromRefreshToken;
  final Future<GetTokensFromRefreshTokenResponse> Function(
    GetTokensFromRefreshTokenRequest,
  )?
  _getTokensFromRefreshTokenWithRequest;

  @override
  SmithyOperation<AssociateSoftwareTokenResponse> associateSoftwareToken(
    AssociateSoftwareTokenRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_associateSoftwareToken);

  @override
  SmithyOperation<ChangePasswordResponse> changePassword(
    ChangePasswordRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_changePassword);

  @override
  SmithyOperation<ConfirmDeviceResponse> confirmDevice(
    ConfirmDeviceRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_confirmDevice);

  @override
  SmithyOperation<ConfirmForgotPasswordResponse> confirmForgotPassword(
    ConfirmForgotPasswordRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_confirmForgotPassword);

  @override
  SmithyOperation<ConfirmSignUpResponse> confirmSignUp(
    ConfirmSignUpRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_confirmSignUp);

  @override
  SmithyOperation<void> deleteUser(
    DeleteUserRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_deleteUser);

  @override
  SmithyOperation<void> forgetDevice(
    ForgetDeviceRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_forgetDevice);

  @override
  SmithyOperation<ForgotPasswordResponse> forgotPassword(
    ForgotPasswordRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_forgotPassword);

  @override
  SmithyOperation<GetDeviceResponse> getDevice(
    GetDeviceRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_getDevice);

  @override
  SmithyOperation<GetUserResponse> getUser(
    GetUserRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_getUser);

  @override
  SmithyOperation<GetUserAttributeVerificationCodeResponse>
  getUserAttributeVerificationCode(
    GetUserAttributeVerificationCodeRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_getUserAttributeVerificationCode);

  @override
  SmithyOperation<GlobalSignOutResponse> globalSignOut(
    GlobalSignOutRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_globalSignOut);

  @override
  SmithyOperation<InitiateAuthResponse> initiateAuth(
    InitiateAuthRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(
    _initiateAuth == null ? null : () => _initiateAuth(input),
  );

  @override
  SmithyOperation<ListDevicesResponse> listDevices(
    ListDevicesRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_listDevices);

  @override
  SmithyOperation<ResendConfirmationCodeResponse> resendConfirmationCode(
    ResendConfirmationCodeRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_resendConfirmationCode);

  @override
  SmithyOperation<RespondToAuthChallengeResponse> respondToAuthChallenge(
    RespondToAuthChallengeRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(
    _respondToAuthChallenge == null
        ? null
        : () => _respondToAuthChallenge(input),
  );

  @override
  SmithyOperation<RevokeTokenResponse> revokeToken(
    RevokeTokenRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_revokeToken);

  @override
  SmithyOperation<SignUpResponse> signUp(
    SignUpRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_signUp);

  @override
  SmithyOperation<UpdateDeviceStatusResponse> updateDeviceStatus(
    UpdateDeviceStatusRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_updateDeviceStatus);

  @override
  SmithyOperation<UpdateUserAttributesResponse> updateUserAttributes(
    UpdateUserAttributesRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_updateUserAttributes);

  @override
  SmithyOperation<VerifySoftwareTokenResponse> verifySoftwareToken(
    VerifySoftwareTokenRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_verifySoftwareToken);

  @override
  SmithyOperation<VerifyUserAttributeResponse> verifyUserAttribute(
    VerifyUserAttributeRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_verifyUserAttribute);

  @override
  SmithyOperation<SetUserMfaPreferenceResponse> setUserMfaPreference(
    SetUserMfaPreferenceRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_setUserMfaPreference);

  @override
  SmithyOperation<GetTokensFromRefreshTokenResponse> getTokensFromRefreshToken(
    GetTokensFromRefreshTokenRequest input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(
    _getTokensFromRefreshTokenWithRequest != null
        ? () => _getTokensFromRefreshTokenWithRequest(input)
        : _getTokensFromRefreshToken,
  );
}

class MockCognitoIdentityClient implements CognitoIdentityClient {
  MockCognitoIdentityClient({this._getCredentialsForIdentity, this._getId});

  final Future<GetCredentialsForIdentityResponse> Function()?
  _getCredentialsForIdentity;
  final Future<GetIdResponse> Function()? _getId;

  @override
  SmithyOperation<GetCredentialsForIdentityResponse> getCredentialsForIdentity(
    GetCredentialsForIdentityInput input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_getCredentialsForIdentity);

  @override
  SmithyOperation<GetIdResponse> getId(
    GetIdInput input, {
    AWSHttpClient? client,
    AWSCredentialsProvider? credentialsProvider,
  }) => _mockIfProvided(_getId);
}
