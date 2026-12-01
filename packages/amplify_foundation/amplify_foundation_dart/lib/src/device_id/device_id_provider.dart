// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:amplify_foundation_dart/src/device_id/process_lock.dart'
    if (dart.library.io) 'package:amplify_foundation_dart/src/device_id/process_lock.native.dart';

/// Storage key for the install-level device ID.
const zDeviceIdKey = 'com.amplifyframework.device_id';

const _lockName = '$zDeviceIdKey.lock';

/// {@template amplify_foundation_dart.device_id_storage}
/// Where a [DeviceIdProvider] keeps the device ID.
///
/// Every package sharing the ID must use storage that reads and writes the
/// same entry, and must not expose a written value before the write
/// completes.
/// {@endtemplate}
abstract interface class DeviceIdStorage {
  /// Returns the stored ID, or `null` if none or an empty one is stored.
  Future<String?> read();

  /// Stores [id]. Returns whether the platform accepted the write.
  Future<bool> write(String id);

  /// Removes the stored ID. Returns whether the platform accepted it.
  Future<bool> remove();
}

/// {@template amplify_foundation_dart.device_id_provider}
/// Reads, creates and clears the install-level device ID in [DeviceIdStorage].
///
/// Calls run one at a time in each isolate and, in Flutter outside the web,
/// under a lock shared by every isolate in the process. A new ID is returned
/// only once its write is accepted. The lock does not span processes, and it
/// only keeps isolates consistent where the storage reads the platform on
/// every call: Android, iOS and macOS. On Linux and Windows the
/// `shared_preferences` store caches values per isolate.
/// {@endtemplate}
final class DeviceIdProvider {
  /// {@macro amplify_foundation_dart.device_id_provider}
  const DeviceIdProvider(this._storage, {required this._newId});

  final DeviceIdStorage _storage;
  final String Function() _newId;

  // The last queued call, or `null` when none is pending.
  static Future<void>? _tail;

  /// Returns the stored ID, or creates and stores one when none is stored.
  /// Throws if the new ID cannot be stored.
  Future<String> getOrCreate() => _serialize(() async {
    if (await _storage.read() case final existing?) return existing;
    final id = _newId();
    final bool stored;
    try {
      stored = await _storage.write(id);
    } on Object {
      await _removeIfStored(id);
      rethrow;
    }
    if (!stored) {
      await _removeIfStored(id);
      throw StateError('Failed to store the device ID');
    }
    // If another isolate took over a lock this one still held, return the ID
    // that was stored last.
    return await _storage.read() ?? id;
  });

  /// Returns the stored ID, or `null` if none is stored.
  Future<String?> read() => _serialize(_storage.read);

  /// Removes the stored ID. IDs callers already read are not updated.
  Future<void> clear() => _serialize(() async {
    if (!await _storage.remove()) {
      throw StateError('Failed to clear the device ID');
    }
  });

  static Future<T> _serialize<T>(Future<T> Function() action) {
    Future<T> run() => withProcessLock(_lockName, action);
    final previous = _tail;
    final result = previous == null ? run() : previous.then((_) => run());
    final tail = result.then<void>((_) {}, onError: (Object _) {});
    _tail = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_tail, tail)) _tail = null;
      }),
    );
    return result;
  }

  // A rejected write can still leave the value on some platforms.
  Future<void> _removeIfStored(String id) async {
    try {
      if (await _storage.read() == id) await _storage.remove();
    } on Object {
      // The write error is the one to report.
    }
  }
}
