// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_kinesis_dart/src/amplify_kinesis_client.dart'
    show AmplifyKinesisClient;
import 'package:amplify_kinesis_dart/src/exception/amplify_kinesis_exception.dart'
    show KinesisValidationException;
import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:meta/meta.dart';

/// {@template amplify_kinesis.amplify_kinesis_client_options}
/// Configuration options for [AmplifyKinesisClient].
/// {@endtemplate}
final class AmplifyKinesisClientOptions {
  /// {@macro amplify_kinesis.amplify_kinesis_client_options}
  const AmplifyKinesisClientOptions({
    this.cacheMaxBytes = 5 * 1024 * 1024,
    this.maxRetries = 5,
    this.flushStrategy = const FlushInterval(),
    this.cacheIdentifier,
  });

  /// Maximum size of the local cache in bytes.
  ///
  /// Defaults to 5 MB.
  final int cacheMaxBytes;

  /// Maximum number of retry attempts for failed records.
  ///
  /// Defaults to 5.
  final int maxRetries;

  /// Strategy for automatic flushing of cached records.
  ///
  /// Defaults to [FlushInterval] with a 30-second interval.
  final FlushStrategy flushStrategy;

  /// Names this client's offline cache within its region.
  ///
  /// Defaults to `null`: the cache every client of the region shares.
  ///
  /// A flush sends every record in the cache with the flushing client's
  /// credentials, so give each signed-in session its own identifier. The
  /// storage name holds an unsalted SHA-256 of the identifier, not the
  /// identifier itself. An empty identifier makes `create` throw
  /// [KinesisValidationException].
  ///
  /// When set, a flush whose credentials provider throws a
  /// `CredentialsException` with the `discard` disposition (a signed-out
  /// session) deletes every record cached when that flush began.
  @experimental
  final String? cacheIdentifier;
}
