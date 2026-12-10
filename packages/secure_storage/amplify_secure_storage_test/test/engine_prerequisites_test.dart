// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Tests that pin how FileKeyValueStore behaves today when two stores share
// one file, and when the file does not parse. A standalone Cognito engine
// runs several sessions, possibly in several isolates or app instances, on
// one storage file, so it needs writes that take a file lock, writes that
// are atomic, and the option to keep a file it cannot read. Each test asserts
// today's behaviour and flips when that change lands; the test then asserts
// the fixed behaviour and stays as a regression test.

@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:amplify_secure_storage_dart/src/utils/file_key_value_store.dart';
import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:test/test.dart';

/// Holds every reader of the file until [parties] readers have arrived, so
/// that two stores both read the file before either writes it back.
///
/// The readers arrive in the same microtask turn today, so the interleaving
/// does not depend on timing. [timeout] only matters once stores on one file
/// are serialized: the first reader then waits alone, gives up after
/// [timeout] and proceeds, and the test sees no lost write.
class _ReadBarrier {
  _ReadBarrier(this.parties);

  /// How long the first reader waits for the others before it proceeds.
  static const timeout = Duration(seconds: 1);

  final int parties;
  final _released = Completer<void>();
  int _arrived = 0;
  bool armed = false;

  /// Whether every reader arrived, rather than the first giving up.
  bool get allArrived => _released.isCompleted;

  Future<void> arrive() async {
    if (!armed) return;
    _arrived++;
    if (_arrived == parties) {
      armed = false;
      _released.complete();
    }
    await _released.future.timeout(timeout, onTimeout: () {});
  }
}

/// A file system over [_files] whose files wait at [barrier] before each
/// `readAsString`.
class _BarrierFileSystem extends ForwardingFileSystem {
  _BarrierFileSystem(this._files, this.barrier) : super(_files);

  final FileSystem _files;
  final _ReadBarrier barrier;

  @override
  File file(dynamic path) => _BarrierFile(this, _files.file(path));
}

class _BarrierFile extends ForwardingFileSystemEntity<File, io.File>
    with ForwardingFile {
  _BarrierFile(this.fileSystem, this.delegate);

  @override
  final _BarrierFileSystem fileSystem;

  @override
  final File delegate;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    await fileSystem.barrier.arrive();
    return delegate.readAsString(encoding: encoding);
  }

  @override
  Directory wrapDirectory(io.Directory delegate) =>
      fileSystem._files.directory(delegate.path);

  @override
  File wrapFile(io.File delegate) =>
      _BarrierFile(fileSystem, fileSystem._files.file(delegate.path));

  @override
  Link wrapLink(io.Link delegate) => fileSystem._files.link(delegate.path);
}

void main() {
  group('FileKeyValueStore with two stores on one file or a bad file', () {
    late MemoryFileSystem memory;

    setUp(() async {
      memory = MemoryFileSystem();
      await memory.file('dir/store.json').create(recursive: true);
      await memory.file('dir/store.json').writeAsString('{}');
    });

    FileKeyValueStore store(FileSystem fs) =>
        FileKeyValueStore(path: 'dir', fileName: 'store.json', fs: fs);

    // Writes are queued per store object, and each write reads the whole
    // file, changes one key and writes the whole file back. Two objects on
    // one file (two isolates, two app instances) both read before either
    // writes, so the second write drops the first one's key. Flips when
    // writes take a file lock.
    test('two stores on one file lose a write', () async {
      final barrier = _ReadBarrier(2);
      final fs = _BarrierFileSystem(memory, barrier);
      final a = store(fs);
      final b = store(fs);

      barrier.armed = true;
      await Future.wait([
        a.writeKey(key: 'a', value: 'from a'),
        b.writeKey(key: 'b', value: 'from b'),
      ]);

      expect(barrier.allArrived, isTrue, reason: 'Both stores read the file.');
      final stored = jsonDecode(
        await memory.file('dir/store.json').readAsString(),
      ) as Map<String, Object?>;
      expect(
        stored.keys,
        hasLength(1),
        reason: 'One of the two writes is lost.',
      );
    });

    // For contrast: one store object queues its own writes, so none is lost.
    test('one store keeps both writes', () async {
      final a = store(memory);
      await Future.wait([
        a.writeKey(key: 'a', value: 'first'),
        a.writeKey(key: 'b', value: 'second'),
      ]);
      expect(await a.readKey(key: 'a'), 'first');
      expect(await a.readKey(key: 'b'), 'second');
    });

    // A file that does not parse, for example one cut short by a crash during
    // a write that is not atomic, is replaced with an empty map, so every key
    // in it is gone. Flips when an unreadable file is kept (behind a storage
    // option) and the write is atomic.
    test('a truncated file is wiped', () async {
      final a = store(memory);
      await a.writeKey(key: 'session', value: 'tokens');
      await a.writeKey(key: 'other', value: 'more tokens');
      final file = memory.file('dir/store.json');
      final contents = await file.readAsString();
      await file.writeAsString(contents.substring(0, contents.length ~/ 2));

      expect(await a.readKey(key: 'session'), isNull);
      expect(await file.readAsString(), '{}');
    });
  });
}
