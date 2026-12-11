// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

/// {@macro amplify_db_common.connect}
///
/// Creates the executor in a new background isolate.
/// See [Using drift in a background isolate](https://drift.simonbinder.eu/docs/advanced-features/isolates/#initialization-on-the-main-thread)
/// and [the drift native example](https://github.com/simolus3/drift/blob/3253cd7ead51d7b163542929eb0fc8daee573fce/examples/app/lib/database/connection/native.dart)
/// for more info.
QueryExecutor connect({required String name, FutureOr<String>? path}) {
  assert(path != null, 'path cannot be null on vm.');

  return DatabaseConnection.delayed(
    Future.sync(() async {
      final resolvedPath = await path;
      final dbPath = p.join(resolvedPath!, 'com.amplify.$name.sqlite');

      final receiveDriftIsolate = ReceivePort();
      final driftIsolateExit = ReceivePort();
      await Isolate.spawn(
        _entrypointForDriftIsolate,
        _IsolateStartRequest(receiveDriftIsolate.sendPort, dbPath),
        onExit: driftIsolateExit.sendPort,
      );

      final driftIsolate = await receiveDriftIsolate.first as DriftIsolate;
      // The isolate serves only this connection, so closing the connection
      // shuts the isolate down, which closes the database file.
      final connection = await driftIsolate.connect(singleClientMode: true);
      return connection.withExecutor(
        connection.executor.interceptWith(
          _AwaitIsolateExit(driftIsolateExit.first),
          sticky: false,
        ),
      );
    }),
  ).executor;
}

/// Completes `close()` only once the drift isolate has exited, and with it
/// released the database file. Until then the file cannot be deleted on
/// Windows.
class _AwaitIsolateExit extends QueryInterceptor {
  _AwaitIsolateExit(this._exited);

  final Future<Object?> _exited;

  @override
  Future<void> close(QueryExecutor inner) async {
    await inner.close();
    await _exited;
  }
}

class _IsolateStartRequest {
  _IsolateStartRequest(this.talkToMain, this.databasePath);

  final SendPort talkToMain;
  final String databasePath;
}

void _entrypointForDriftIsolate(_IsolateStartRequest request) {
  final databaseImpl = NativeDatabase(File(request.databasePath));

  final driftServer = DriftIsolate.inCurrent(
    () => DatabaseConnection(databaseImpl),
    killIsolateWhenDone: true,
  );

  request.talkToMain.send(driftServer);
}
