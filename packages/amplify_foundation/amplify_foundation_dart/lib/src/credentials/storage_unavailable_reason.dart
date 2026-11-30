// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';

/// {@template amplify_foundation_dart.storage_unavailable_reason}
/// Why secure storage could not be read or written.
///
/// A storage failure is not the same as having no credentials: a locked
/// device resolves on its own, a misconfigured entitlement never does.
///
/// May gain values in a minor release.
/// {@endtemplate}
@experimental
enum StorageUnavailableReason {
  /// The device is locked, so protected storage is unreadable. Retry once
  /// the device is unlocked.
  locked,

  /// A transient I/O or keystore failure. Retry with backoff.
  interrupted,

  /// An entitlement or access group misconfiguration. Retrying will not
  /// help.
  denied,
}
