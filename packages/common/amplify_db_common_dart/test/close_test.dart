// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:io';

import 'package:amplify_db_common_dart/amplify_db_common_dart.dart';
import 'package:test/test.dart';

import 'util.dart';

/// Paths under [directory] this process holds open, or null where the
/// platform gives no way to list them. On Windows an open file cannot be
/// deleted, so deleting the directory checks the same thing.
List<String>? openFilesUnder(String directory) {
  if (Platform.isLinux) {
    // Each entry is a symlink to the open file. Following links would
    // report entries for regular files as File, not Link.
    return Directory('/proc/self/fd')
        .listSync(followLinks: false)
        .whereType<Link>()
        .map((fd) {
          try {
            return fd.targetSync();
          } on FileSystemException {
            return null;
          }
        })
        .whereType<String>()
        .where((target) => target.startsWith(directory))
        .toList();
  }
  if (Platform.isMacOS) {
    final result = Process.runSync('lsof', ['-p', '$pid', '-Fn']);
    if (result.exitCode != 0) return null;
    return (result.stdout as String)
        .split('\n')
        .where((line) => line.startsWith('n$directory'))
        .map((line) => line.substring(1))
        .toList();
  }
  return null;
}

void main() {
  test('close releases the database file before it completes', () async {
    // Given: an open connection that has written to its database file
    // When: the connection is closed
    // Then: once close() completes, no file under its directory is open
    // and the directory can be deleted
    final directory = Directory.systemTemp.createTempSync('db_common_close_');
    final path = directory.resolveSymbolicLinksSync();
    final executor = connect(name: 'CloseTest', path: path);
    await executor.ensureOpen(TestQueryExecutorUser());
    await executor.runCustom('CREATE TABLE t (x INTEGER)');
    await executor.runInsert('INSERT INTO t (x) VALUES (?)', [1]);
    expect(openFilesUnder(path) ?? ['unknown'], isNotEmpty);

    await executor.close();

    final open = openFilesUnder(path);
    if (open != null) expect(open, isEmpty);
    directory.deleteSync(recursive: true);
  });
}
