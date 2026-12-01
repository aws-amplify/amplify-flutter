// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_event_enrichment/src/constants.dart';
import 'package:amplify_foundation_dart/device_id.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:uuid/uuid.dart';

/// {@template amplify_event_enrichment.client_id_provider}
/// Provides the persistent client ID stamped on every enriched event.
///
/// The ID must be stable for the lifetime of the install. If
/// [getClientId] throws or returns an empty ID,
/// `EventEnrichmentClientFlutter.create` logs a warning and uses one ephemeral
/// ID for every client in the isolate that falls back.
/// {@endtemplate}
abstract interface class ClientIdProvider {
  /// Returns the persistent, non-empty client ID, creating one if none is
  /// stored. Throws if a new ID cannot be persisted.
  Future<String> getClientId();

  /// Removes the persisted client ID, so the next [getClientId] creates a new
  /// one. Running clients keep the ID they already read.
  Future<void> clear();
}

/// {@template amplify_event_enrichment.shared_preferences_client_id_provider}
/// Reads or creates the persistent client ID at [zClientIdStorageKey] in
/// SharedPreferences.
///
/// Reads and writes go through [DeviceIdProvider], which the Connect client
/// also uses, so both packages resolve and clear the same ID. Apps that
/// changed the `SharedPreferences` prefix get a new ID once.
/// {@endtemplate}
final class SharedPreferencesClientIdProvider implements ClientIdProvider {
  /// {@macro amplify_event_enrichment.shared_preferences_client_id_provider}
  const SharedPreferencesClientIdProvider();

  static final _provider = DeviceIdProvider(
    const _SharedPreferencesStorage(),
    newId: const Uuid().v4,
  );

  @override
  Future<String> getClientId() => _provider.getOrCreate();

  @override
  Future<void> clear() => _provider.clear();
}

// The legacy `SharedPreferences` entry, written through the platform store
// so no value is exposed before its write completes. Kept in step with the
// Connect client's copy.
final class _SharedPreferencesStorage implements DeviceIdStorage {
  const _SharedPreferencesStorage();

  static const _storeKey = 'flutter.$zClientIdStorageKey';

  static SharedPreferencesStorePlatform get _store =>
      SharedPreferencesStorePlatform.instance;

  @override
  Future<String?> read() async {
    final values = await _store.getAllWithParameters(
      GetAllParameters(
        filter: PreferencesFilter(prefix: _storeKey, allowList: {_storeKey}),
      ),
    );
    final value = values[_storeKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  @override
  Future<bool> write(String id) => _store.setValue('String', _storeKey, id);

  @override
  Future<bool> remove() => _store.remove(_storeKey);
}
