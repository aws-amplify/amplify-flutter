// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_foundation_dart/device_id.dart';

/// SharedPreferences key for the persistent client/device ID.
///
/// This is the shared [zDeviceIdKey], which the Connect client also uses, so
/// both packages share one ID. `shared_preferences` prefixes stored keys with
/// `flutter.`, so the ID is shared across Flutter packages but not with native
/// Amplify SDKs.
///
/// The value follows [zDeviceIdKey], which is internal to Amplify packages.
const zClientIdStorageKey = zDeviceIdKey;
