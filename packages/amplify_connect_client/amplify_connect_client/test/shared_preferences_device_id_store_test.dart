// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:amplify_connect_client/amplify_connect_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

// The contract shared with the event enrichment client.
const _key = 'com.amplifyframework.device_id';
const _storeKey = 'flutter.$_key';
const _lockName = '$_key.lock';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final store = SharedPreferencesDeviceIdStore();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDown(() {
    expect(
      IsolateNameServer.lookupPortByName(_lockName),
      isNull,
      reason: 'the lock is released',
    );
  });

  test('keeps an ID stored by an earlier release', () async {
    SharedPreferences.setMockInitialValues({_key: 'existing'});

    expect(await store.getOrCreateDeviceId(), 'existing');
    expect(await store.readDeviceId(), 'existing');
  });

  test('stores a new ID where legacy SharedPreferences reads it', () async {
    final id = await store.getOrCreateDeviceId();

    expect(await store.getOrCreateDeviceId(), id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getString(_key), id);
  });

  test('replaces an empty stored ID', () async {
    SharedPreferences.setMockInitialValues({_key: ''});

    expect(await store.readDeviceId(), isNull);
    expect(await store.getOrCreateDeviceId(), isNotEmpty);
  });

  test('concurrent calls write and return one ID', () async {
    final platform = _GatedStore();
    SharedPreferencesStorePlatform.instance = platform;

    final ids = await Future.wait([
      store.getOrCreateDeviceId(),
      SharedPreferencesDeviceIdStore().getOrCreateDeviceId(),
      store.getOrCreateDeviceId(),
    ]);

    expect(ids.toSet(), hasLength(1));
    expect(platform.writes, 1);
  });

  test('exposes a new ID only once its write succeeds', () async {
    final platform = _GatedStore()..gate = Completer();
    SharedPreferencesStorePlatform.instance = platform;
    addTearDown(() {
      if (!platform.gate!.isCompleted) platform.gate!.complete();
    });

    final created = store.getOrCreateDeviceId();
    final read = store.readDeviceId();
    var readDone = false;
    unawaited(read.then((_) => readDone = true));
    await pumpEventQueue();

    expect(platform.writes, 1);
    expect(readDone, isFalse);
    // Fails if the ID is written through the legacy cache, which Connect
    // 2.16.0 reads directly.
    expect((await SharedPreferences.getInstance()).getString(_key), isNull);

    platform.gate!.complete();
    expect(await read, await created);
  });

  test('throws and stores nothing when the write is rejected', () async {
    final platform = _GatedStore()..accept = false;
    SharedPreferencesStorePlatform.instance = platform;

    await expectLater(store.getOrCreateDeviceId(), throwsStateError);
    expect(await store.readDeviceId(), isNull);
    expect(platform.data, isNot(contains(_storeKey)));

    platform.accept = true;
    final id = await store.getOrCreateDeviceId();
    expect(await store.readDeviceId(), id);
  });

  test('rethrows and stores nothing when the write throws', () async {
    final platform = _GatedStore()..error = Exception('disk full');
    SharedPreferencesStorePlatform.instance = platform;

    await expectLater(store.getOrCreateDeviceId(), throwsException);
    expect(platform.data, isNot(contains(_storeKey)));
  });

  test('clear resets the ID', () async {
    final first = await store.getOrCreateDeviceId();

    await store.clear();

    expect(await store.readDeviceId(), isNull);
    expect(await store.getOrCreateDeviceId(), isNot(first));
  });

  test('clear throws when the platform rejects it', () async {
    SharedPreferencesStorePlatform.instance = _GatedStore()
      ..acceptRemove = false;

    await expectLater(store.clear(), throwsStateError);
  });

  test('waits while another package holds the lock', () async {
    final holder = await _LockHolder.start();
    addTearDown(holder.stop);
    expect(IsolateNameServer.lookupPortByName(_lockName), isNotNull);

    var done = false;
    final created = store.getOrCreateDeviceId().whenComplete(() => done = true);
    // Longer than a ping timeout, so a live holder is not taken over.
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(done, isFalse, reason: 'the lock is held elsewhere');

    await holder.release();
    expect(await created, isNotEmpty);
  });

  test('isolates sharing a store resolve one ID', () async {
    final host = _StoreHost();
    addTearDown(host.port.close);
    SharedPreferencesStorePlatform.instance = host.local;
    final ready = ReceivePort();
    final result = ReceivePort();
    await Isolate.spawn(_createInIsolate, [
      host.port.sendPort,
      ready.sendPort,
      result.sendPort,
    ]);
    (await ready.first as SendPort).send(null);

    final ids = await Future.wait([
      store.getOrCreateDeviceId(),
      result.first.then((id) => id as String),
    ]);

    expect(ids[0], ids[1]);
    expect(host.data[_storeKey], ids[0]);
    expect(host.writes, 1);
  });

  test('takes over a lock held by a dead isolate', () async {
    final exited = ReceivePort();
    final control = ReceivePort();
    await Isolate.spawn(
      (SendPort port) => port.send(Isolate.current.controlPort),
      control.sendPort,
      onExit: exited.sendPort,
    );
    final deadPort = await control.first as SendPort;
    await exited.first;
    expect(IsolateNameServer.registerPortWithName(deadPort, _lockName), true);

    expect(await store.getOrCreateDeviceId(), isNotEmpty);
  });
}

Future<void> _createInIsolate(List<SendPort> ports) async {
  SharedPreferencesStorePlatform.instance = _RemoteStore(ports[0]);
  final go = ReceivePort();
  ports[1].send(go.sendPort);
  await go.first;
  ports[2].send(await SharedPreferencesDeviceIdStore().getOrCreateDeviceId());
}

/// A live isolate that holds the lock, as another package's copy would.
final class _LockHolder {
  _LockHolder._(this._isolate, this._release);

  final Isolate _isolate;
  final SendPort _release;

  static Future<_LockHolder> start() async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(_hold, ready.sendPort);
    return _LockHolder._(isolate, await ready.first as SendPort);
  }

  static Future<void> _hold(SendPort ready) async {
    final release = ReceivePort();
    IsolateNameServer.registerPortWithName(
      Isolate.current.controlPort,
      _lockName,
    );
    ready.send(release.sendPort);
    final reply = await release.first as SendPort;
    IsolateNameServer.removePortNameMapping(_lockName);
    reply.send(null);
  }

  Future<void> release() async {
    final reply = ReceivePort();
    _release.send(reply.sendPort);
    await reply.first;
  }

  void stop() => _isolate.kill();
}

const _writeDelay = Duration(milliseconds: 100);

/// The platform store shared by isolates, hosted by the test isolate.
final class _StoreHost {
  _StoreHost() {
    port.listen((message) async {
      final [op, key, value, reply] = message as List<Object?>;
      (reply! as SendPort).send(await _handle(op! as String, key, value));
    });
  }

  final port = ReceivePort();
  final data = <String, Object>{};
  int writes = 0;

  late final local = _RemoteStore(port.sendPort);

  Future<Object?> _handle(String op, Object? key, Object? value) async {
    switch (op) {
      case 'getAll':
        return Map<String, Object>.of(data);
      case 'set':
        writes++;
        await Future<void>.delayed(_writeDelay);
        data[key! as String] = value!;
        return true;
      default:
        data.remove(key);
        return true;
    }
  }
}

final class _RemoteStore extends SharedPreferencesStorePlatform {
  _RemoteStore(this._host);

  final SendPort _host;

  Future<Object?> _call(String op, [String? key, Object? value]) async {
    final reply = ReceivePort();
    _host.send([op, key, value, reply.sendPort]);
    try {
      return await reply.first;
    } finally {
      reply.close();
    }
  }

  @override
  Future<Map<String, Object>> getAll() async =>
      (await _call('getAll'))! as Map<String, Object>;

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) => _filtered(getAll(), parameters);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      (await _call('set', key, value))! as bool;

  @override
  Future<bool> remove(String key) async =>
      (await _call('remove', key))! as bool;

  @override
  Future<bool> clear() => throw UnimplementedError();
}

final class _GatedStore extends InMemorySharedPreferencesStore {
  _GatedStore() : super.empty();

  final data = <String, Object>{};
  Completer<void>? gate;
  bool accept = true;
  bool acceptRemove = true;
  Exception? error;
  int writes = 0;

  @override
  Future<Map<String, Object>> getAll() async => Map.of(data);

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) => _filtered(getAll(), parameters);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes++;
    await gate?.future;
    if (error case final error?) throw error;
    // A rejected write can still land, as on some platforms.
    data[key] = value;
    return accept;
  }

  @override
  Future<bool> remove(String key) async {
    if (!acceptRemove) return false;
    data.remove(key);
    return true;
  }
}

Future<Map<String, Object>> _filtered(
  Future<Map<String, Object>> all,
  GetAllParameters parameters,
) async {
  final PreferencesFilter(:prefix, :allowList) = parameters.filter;
  return {
    for (final MapEntry(:key, :value) in (await all).entries)
      if (key.startsWith(prefix) && (allowList?.contains(key) ?? true))
        key: value,
  };
}
