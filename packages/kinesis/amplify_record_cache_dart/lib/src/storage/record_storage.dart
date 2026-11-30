// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_record_cache_dart/src/exception/record_cache_exception.dart';
import 'package:amplify_record_cache_dart/src/model/record.dart';
import 'package:amplify_record_cache_dart/src/model/record_input.dart';
import 'package:meta/meta.dart';

export 'package:amplify_record_cache_dart/src/model/record.dart';

/// Default recovery suggestion for wrapped database errors.
const defaultRecoverySuggestion =
    'This is an internal error. Please report it as a bug.';

/// {@template amplify_record_cache.record_storage}
/// Abstract base class for record persistence.
///
/// Implementations provide platform-specific storage (SQLite on VM,
/// IndexedDB on web, in-memory fallback). Validation of record size
/// and cache limits is handled here in [addRecord]; subclasses
/// implement [writeRecord] for the actual write.
///
/// Service-specific validation (e.g. partition key length for KDS)
/// should be performed by the client before calling [addRecord].
///
/// All public methods wrap unexpected errors as
/// [RecordCacheDatabaseException]. Subclasses throw
/// [RecordCacheException] subtypes for known errors; anything else is
/// caught and wrapped automatically.
/// {@endtemplate}
abstract class RecordStorage {
  /// {@macro amplify_record_cache.record_storage}
  RecordStorage({
    required this._maxCacheBytes,
    required this._maxRecordsPerBatch,
    required this._maxBytesPerBatch,
    required this._maxRecordSizeBytes,
    int initialCachedSize = 0,
  }) : cachedSize = initialCachedSize;

  final int _maxCacheBytes;
  final int _maxRecordsPerBatch;
  final int _maxBytesPerBatch;
  final int _maxRecordSizeBytes;

  /// The current total cached size in bytes.
  @protected
  int cachedSize;

  /// Returns the in-memory cached size directly (O(1), no storage query).
  @visibleForTesting
  int getCurrentCacheSize() => cachedSize;

  /// The maximum cache size in bytes.
  int get maxCacheBytes => _maxCacheBytes;

  /// Maximum number of records per batch.
  int get maxRecordsPerBatch => _maxRecordsPerBatch;

  /// Maximum total bytes per batch.
  int get maxBytesPerBatch => _maxBytesPerBatch;

  /// Validates and saves a record to storage.
  /// Throws [RecordCacheValidationException] on invalid input.
  /// Throws [RecordCacheLimitExceededException] if the cache is full.
  /// Throws [RecordCacheDatabaseException] on storage errors.
  Future<void> addRecord(RecordInput record) =>
      _wrap('Failed to add record to cache', () async {
        if (record.dataSize > _maxRecordSizeBytes) {
          throw RecordCacheValidationException(
            'Record size (${record.dataSize} bytes) exceeds the maximum '
                'of $_maxRecordSizeBytes bytes.',
            'Reduce the record payload size.',
          );
        }
        if (cachedSize + record.dataSize > _maxCacheBytes) {
          throw RecordCacheLimitExceededException(
            'Cache size limit exceeded: '
                '${cachedSize + record.dataSize} bytes > $_maxCacheBytes bytes',
            'Call flush() to send cached records or increase cache size limit.',
          );
        }
        await writeRecord(record);
        cachedSize += record.dataSize;
      });

  /// Retrieves records grouped by stream.
  Future<Map<String, List<Record>>> getRecordsByStream() =>
      _wrap('Could not retrieve records from storage', doGetRecordsByStream);

  /// Deletes records by their IDs and refreshes [cachedSize].
  Future<void> deleteRecords(Iterable<int> ids) =>
      _wrap('Failed to delete records from cache', () async {
        await doDeleteRecords(ids);
        cachedSize = await doQueryCacheSize();
      });

  /// Returns the largest record ID in storage, or `null` when it is empty.
  ///
  /// IDs only grow, so every record stored so far has an ID at or below it
  /// and every later record an ID above it.
  Future<int?> maxRecordId() =>
      _wrap('Failed to read the largest record id', doMaxRecordId);

  /// Deletes every record whose ID is at or below [id], in every stream,
  /// and refreshes [cachedSize].
  Future<void> deleteRecordsUpTo(int id) =>
      _wrap('Failed to delete records from cache', () async {
        await doDeleteRecordsUpTo(id);
        cachedSize = await doQueryCacheSize();
      });

  /// Increments the retry count for the specified records.
  Future<void> incrementRetryCount(Iterable<int> ids) => _wrap(
    'Failed to increment retry count',
    () => doIncrementRetryCount(ids),
  );

  /// Returns the total number of cached records.
  Future<int> getRecordCount() =>
      _wrap('Failed to get record count', doGetRecordCount);

  /// Deletes all records and resets [cachedSize] to 0.
  Future<void> clearRecords() => _wrap('Failed to clear cache', () async {
    await doClearRecords();
    cachedSize = 0;
  });

  /// Closes the storage and releases resources.
  Future<void> close() => _wrap('Failed to close storage', doClose);

  /// Writes a validated record to the underlying storage.
  @protected
  Future<void> writeRecord(RecordInput record);

  /// Retrieves records grouped by stream name.
  @protected
  Future<Map<String, List<Record>>> doGetRecordsByStream();

  /// Deletes records by their IDs.
  @protected
  Future<void> doDeleteRecords(Iterable<int> ids);

  /// Returns the largest record ID, or `null` when there are no records.
  @protected
  Future<int?> doMaxRecordId();

  /// Deletes every record whose ID is at or below [id].
  @protected
  Future<void> doDeleteRecordsUpTo(int id);

  /// Increments the retry count for the specified records.
  @protected
  Future<void> doIncrementRetryCount(Iterable<int> ids);

  /// Returns the total number of cached records.
  @protected
  Future<int> doGetRecordCount();

  /// Deletes all records (without updating [cachedSize] — the base class
  /// resets it to 0).
  @protected
  Future<void> doClearRecords();

  /// Returns the current total cache size in bytes from the underlying
  /// storage. Called by the base class after deletions.
  @protected
  Future<int> doQueryCacheSize();

  /// Closes the storage and releases resources.
  @protected
  Future<void> doClose();

  Future<T> _wrap<T>(String message, Future<T> Function() operation) async {
    try {
      return await operation();
    } on RecordCacheException {
      rethrow;
    } on Object catch (e) {
      throw RecordCacheDatabaseException(message, defaultRecoverySuggestion, e);
    }
  }
}
