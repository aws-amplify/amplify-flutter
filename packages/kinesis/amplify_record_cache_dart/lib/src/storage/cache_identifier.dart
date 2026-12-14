// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:amplify_record_cache_dart/src/exception/record_cache_exception.dart';
import 'package:crypto/crypto.dart';

/// Returns the storage identifier for a client's cache in [region].
///
/// With no [cacheIdentifier] it is [region]: the cache every client of the
/// region shares. Otherwise it is `<region>_<hash>`, where the hash is the
/// lowercase hex SHA-256 of [cacheIdentifier]'s UTF-8 bytes, so the caller's
/// string never reaches a file or database name.
///
/// Throws [RecordCacheValidationException] for an empty [cacheIdentifier].
String recordStorageIdentifier({
  required String region,
  String? cacheIdentifier,
}) {
  if (cacheIdentifier == null) return region;
  if (cacheIdentifier.isEmpty) {
    throw const RecordCacheValidationException(
      'The cache identifier is empty.',
      'Pass a non-empty cache identifier, or none to use the shared cache.',
    );
  }
  final hash = sha256.convert(utf8.encode(cacheIdentifier));
  return '${region}_$hash';
}
