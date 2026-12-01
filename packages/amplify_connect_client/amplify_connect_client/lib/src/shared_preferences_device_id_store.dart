// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_connect_client_dart/amplify_connect_client_dart.dart';
import 'package:amplify_foundation_dart/device_id.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:uuid/uuid.dart';

/// {@template amplify_connect_client.shared_preferences_device_id_store}
/// A [DeviceIdStore] backed by `shared_preferences` under
/// [connectDeviceIdKey].
///
/// Reads and writes go through [DeviceIdProvider], which the event enrichment
/// client also uses, so both packages resolve and clear the same ID.
///
/// The ID is the entry legacy `SharedPreferences` keeps under its default
/// `flutter.` prefix. Apps that changed that prefix get a new ID once. Native
/// Amplify SDKs read the raw platform store, so they resolve a different ID.
///
/// The device id is a random identifier, not a credential, so plain storage is
/// appropriate. Cognito credentials remain in secure storage, managed by
/// Amplify Auth.
/// {@endtemplate}
class SharedPreferencesDeviceIdStore implements DeviceIdStore {
  /// {@macro amplify_connect_client.shared_preferences_device_id_store}
  SharedPreferencesDeviceIdStore({Uuid? uuid})
    : _provider = DeviceIdProvider(
        const _SharedPreferencesStorage(),
        newId: (uuid ?? const Uuid()).v4,
      );

  final DeviceIdProvider _provider;

  @override
  Future<String> getOrCreateDeviceId() => _provider.getOrCreate();

  @override
  Future<String?> readDeviceId() => _provider.read();

  @override
  Future<void> clear() => _provider.clear();
}

// The legacy `SharedPreferences` entry, written through the platform store
// so no value is exposed before its write completes. Kept in step with the
// event enrichment client's copy.
final class _SharedPreferencesStorage implements DeviceIdStorage {
  const _SharedPreferencesStorage();

  static const _storeKey = 'flutter.$zDeviceIdKey';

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
