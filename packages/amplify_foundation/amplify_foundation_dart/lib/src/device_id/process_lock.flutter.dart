// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:isolate';
// Only imported when `dart.library.ui` is available.
// ignore: uri_does_not_exist
import 'dart:ui' show IsolateNameServer;

const _pingTimeout = Duration(seconds: 2);
const _acquireTimeout = Duration(seconds: 10);

/// Runs [action] while this isolate holds the process-wide lock [name].
///
/// `IsolateNameServer` is shared by every isolate in the process, and name
/// registration is atomic. Two consecutive ping timeouts remove the current
/// holder's mapping, so a paused or unresponsive isolate can lose its lock.
/// Throws a [TimeoutException] after at least 10 seconds if the lock remains held.
Future<T> withProcessLock<T>(String name, Future<T> Function() action) async {
  final token = Isolate.current.controlPort;
  final waited = Stopwatch()..start();
  var missedPings = 0;
  while (!IsolateNameServer.registerPortWithName(token, name)) {
    if (waited.elapsed > _acquireTimeout) {
      throw TimeoutException('Timed out waiting for $name', _acquireTimeout);
    }
    final holder = IsolateNameServer.lookupPortByName(name);
    if (holder == null) continue;
    if (await _isAlive(holder)) {
      missedPings = 0;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    } else if (++missedPings >= 2) {
      missedPings = 0;
      _takeOver(name, holder, token);
    }
  }
  try {
    return await action();
  } finally {
    if (IsolateNameServer.lookupPortByName(name) == token) {
      IsolateNameServer.removePortNameMapping(name);
    }
  }
}

// Removes a dead [holder]'s mapping. The guard name stops two waiters from
// both taking over, since each removal would free the lock for the other.
void _takeOver(String name, SendPort holder, SendPort token) {
  final guard = '$name.takeover';
  if (!IsolateNameServer.registerPortWithName(token, guard)) return;
  if (IsolateNameServer.lookupPortByName(name) == holder) {
    IsolateNameServer.removePortNameMapping(name);
  }
  IsolateNameServer.removePortNameMapping(guard);
}

Future<bool> _isAlive(SendPort controlPort) async {
  final response = ReceivePort();
  Isolate(controlPort).ping(response.sendPort);
  try {
    await response.first.timeout(_pingTimeout);
    return true;
  } on TimeoutException {
    return false;
  } finally {
    response.close();
  }
}
