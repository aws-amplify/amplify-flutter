// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:amplify_foundation_dart/device_id.dart';
import 'package:test/test.dart';

void main() {
  late _FakeStorage storage;
  late int created;
  late DeviceIdProvider provider;

  setUp(() {
    storage = _FakeStorage();
    created = 0;
    provider = DeviceIdProvider(storage, newId: () => 'id-${created++}');
  });

  test('keeps a stored ID', () async {
    storage.value = 'existing';

    expect(await provider.getOrCreate(), 'existing');
    expect(storage.writes, 0);
  });

  test('stores and returns a new ID', () async {
    expect(await provider.getOrCreate(), 'id-0');
    expect(await provider.getOrCreate(), 'id-0');
    expect(storage.value, 'id-0');
  });

  test('concurrent calls from two providers write one ID', () async {
    final other = DeviceIdProvider(storage, newId: () => 'other');

    final ids = await Future.wait([
      provider.getOrCreate(),
      other.getOrCreate(),
      other.read().then((id) => id!),
    ]);

    expect(ids.toSet(), {'id-0'});
    expect(storage.writes, 1);
  });

  test('exposes a new ID only once its write is accepted', () async {
    storage.gate = Completer();
    final create = provider.getOrCreate();
    var readDone = false;
    final read = provider.read().whenComplete(() => readDone = true);
    await pumpEventQueue();

    expect(storage.writes, 1);
    expect(readDone, isFalse);

    storage.gate!.complete();
    expect(await read, await create);
  });

  test('returns the stored ID if another writer won', () async {
    storage.overwriteWith = 'other';

    expect(await provider.getOrCreate(), 'other');
  });

  test('throws and stores nothing when the write is rejected', () async {
    storage.accept = false;

    await expectLater(provider.getOrCreate(), throwsStateError);
    expect(storage.value, isNull);
    expect(await provider.read(), isNull);

    storage.accept = true;
    expect(await provider.getOrCreate(), 'id-1');
  });

  test('rethrows and stores nothing when the write throws', () async {
    storage.error = Exception('disk full');

    await expectLater(provider.getOrCreate(), throwsException);
    expect(storage.value, isNull);
  });

  test('clear resets the ID for every provider', () async {
    await provider.getOrCreate();

    await DeviceIdProvider(storage, newId: () => 'x').clear();

    expect(await provider.read(), isNull);
    expect(await provider.getOrCreate(), 'id-1');
  });

  test('clear throws when the removal is rejected', () async {
    storage.acceptRemove = false;

    await expectLater(provider.clear(), throwsStateError);
  });
}

final class _FakeStorage implements DeviceIdStorage {
  String? value;
  Completer<void>? gate;
  bool accept = true;
  bool acceptRemove = true;
  Exception? error;
  String? overwriteWith;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<bool> write(String id) async {
    writes++;
    await gate?.future;
    if (error case final error?) throw error;
    // A rejected write can still land, as on some platforms.
    value = overwriteWith ?? id;
    return accept;
  }

  @override
  Future<bool> remove() async {
    if (!acceptRemove) return false;
    value = null;
    return true;
  }
}
