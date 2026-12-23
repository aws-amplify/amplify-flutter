// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Runs on the host VM through `spawnHybridUri`, so golden tests on the VM
// and in browsers read the same files from `test/golden/`.

import 'dart:io';

import 'package:stream_channel/stream_channel.dart';

/// The environment variable that, set to `1`, writes missing golden files.
const generateEnvironmentKey = 'AMPLIFY_GENERATE_GOLDEN';

/// The environment variable that repeats each capture this many times.
const repeatEnvironmentKey = 'AMPLIFY_GOLDEN_REPEAT';

/// The environment variable naming a directory where a mismatching capture
/// is written, to compare it with its golden file.
const actualDirEnvironmentKey = 'AMPLIFY_GOLDEN_ACTUAL_DIR';

void hybridMain(StreamChannel<Object?> channel, Object? message) {
  final root = Directory('test/golden');
  if (!root.existsSync()) {
    throw StateError(
      'Golden tests must run from the amplify_auth_cognito_test package '
      'root; ${root.absolute.path} does not exist.',
    );
  }
  channel.stream.listen((request) {
    final map = request! as Map<Object?, Object?>;
    final path = map['path'] as String?;
    switch (map['op']) {
      case 'env':
        channel.sink.add({
          'generate': Platform.environment[generateEnvironmentKey] == '1',
          'repeat': Platform.environment[repeatEnvironmentKey],
        });
      case 'read':
        final file = File('${root.path}/$path');
        channel.sink.add(file.existsSync() ? file.readAsStringSync() : null);
      case 'actual':
        final dir = Platform.environment[actualDirEnvironmentKey];
        if (dir != null) {
          File('$dir/$path')
            ..createSync(recursive: true)
            ..writeAsStringSync(map['contents']! as String);
        }
        channel.sink.add('done');
      case 'write':
        final file = File('${root.path}/$path');
        if (file.existsSync()) {
          // Golden files are written once and never overwritten here.
          channel.sink.add('exists');
          return;
        }
        file
          ..createSync(recursive: true)
          ..writeAsStringSync(map['contents']! as String);
        channel.sink.add('written');
    }
  });
}
