// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_record_cache_dart/amplify_record_cache_dart.dart';
import 'package:test/test.dart';

void main() {
  group('recordStorageIdentifier', () {
    test('no cache identifier keeps the region', () {
      // Given: a region and no cache identifier
      // When: the storage identifier is built
      // Then: it is the region, so existing caches are kept
      expect(recordStorageIdentifier(region: 'us-east-1'), 'us-east-1');
    });

    test('a cache identifier appends its SHA-256', () {
      // Given: cache identifiers that differ in case, one with path
      // separators, and one given twice
      // When: their storage identifiers are built
      // Then: each is the region plus the lowercase hex SHA-256 of the
      // identifier's UTF-8 bytes, holding nothing of the identifier itself
      String id(String cacheIdentifier) => recordStorageIdentifier(
        region: 'us-east-1',
        cacheIdentifier: cacheIdentifier,
      );
      // SHA-256("work"), from `printf work | shasum -a 256`.
      expect(
        id('work'),
        'us-east-1_'
        '00e13ed7af55b27622f1d6eab5bec0147e68efe28dc2b12461117afa1a5ed40e',
      );
      expect(id('work'), id('work'));
      expect(id('work').toLowerCase(), isNot(id('WORK').toLowerCase()));
      for (final value in [id('work'), id('WORK'), id('../../etc/Work')]) {
        expect(value, matches(RegExp(r'^us-east-1_[0-9a-f]{64}$')));
      }
    });

    test('hashes raw UTF-8 without Unicode normalization', () {
      // Given: "café" with a precomposed é and with e plus a combining accent
      // When: their storage identifiers are built
      // Then: they differ, each the SHA-256 of its own UTF-8 bytes
      String id(String cacheIdentifier) => recordStorageIdentifier(
        region: 'us-east-1',
        cacheIdentifier: cacheIdentifier,
      );
      expect(
        id('caf\u00E9'),
        'us-east-1_'
        '850f7dc43910ff890f8879c0ed26fe697c93a067ad93a7d50f466a7028a9bf4e',
      );
      expect(
        id('cafe\u0301'),
        'us-east-1_'
        '81ef060bcd98adc7824eb5c1ada83c32491b16018e11e79f00ab9d09e04b015a',
      );
    });

    test('an empty cache identifier is refused', () {
      // Given: an empty cache identifier
      // When: the storage identifier is built
      // Then: it throws RecordCacheValidationException
      expect(
        () => recordStorageIdentifier(region: 'us-east-1', cacheIdentifier: ''),
        throwsA(isA<RecordCacheValidationException>()),
      );
    });
  });
}
