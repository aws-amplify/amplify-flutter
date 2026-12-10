// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Reading, writing and comparing golden files.
///
/// Golden files record the Auth plugin's behaviour before the Cognito engine
/// is moved out of it. They live in `test/golden/Golden*/` and are compared
/// byte for byte. Run with `AMPLIFY_GENERATE_GOLDEN=1` to write the files
/// that are missing; an existing file is never overwritten, so an intended
/// change means deleting the file in a reviewed change (see
/// `tool/cognito_engine/README.md`).
library;

import 'dart:async';
import 'dart:convert';

import 'package:async/async.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

/// How many times each capture runs when generating, to show that it is
/// deterministic.
const generateRepeatCount = 20;

/// Access to the golden files through a hybrid isolate on the host VM.
class GoldenFiles {
  GoldenFiles._(this._channel, this._responses, this.isGenerating, this.repeat);

  /// Opens the golden files for the current test suite.
  static Future<GoldenFiles> open() async {
    final channel = spawnHybridUri('/test/golden/support/fixture_hybrid.dart');
    final responses = StreamQueue(channel.stream);
    channel.sink.add({'op': 'env'});
    final env = (await responses.next)! as Map<Object?, Object?>;
    final isGenerating = env['generate'] == true;
    final repeatValue = env['repeat'] as String?;
    final repeat = isGenerating
        ? generateRepeatCount
        : int.tryParse(repeatValue ?? '') ?? 1;
    return GoldenFiles._(channel, responses, isGenerating, repeat);
  }

  final StreamChannel<Object?> _channel;
  final StreamQueue<Object?> _responses;

  /// Whether missing golden files are written.
  final bool isGenerating;

  /// How many times each capture runs.
  final int repeat;

  /// The contents of the golden file at [path], or `null` if it is missing.
  Future<String?> read(String path) async {
    _channel.sink.add({'op': 'read', 'path': path});
    return await _responses.next as String?;
  }

  Future<void> _write(String path, String contents) async {
    _channel.sink.add({'op': 'write', 'path': path, 'contents': contents});
    await _responses.next;
  }

  /// Compares [value], encoded with [encodeGolden], with the golden file at
  /// [path], writing the file instead if it is missing and generation is on.
  ///
  /// With [compareOnly], both the file's JSON and [value] are first reduced
  /// by it, so only part of the fixture is compared (used where a platform
  /// adds lines of its own).
  Future<void> expectMatches(
    String path,
    Object? value, {
    Object? Function(Object? json)? compareOnly,
  }) async {
    var actual = encodeGolden(value);
    var expected = await read(path);
    if (compareOnly != null && expected != null) {
      actual = encodeGolden(compareOnly(jsonDecode(actual)));
      expected = encodeGolden(compareOnly(jsonDecode(expected)));
    }
    if (expected == null) {
      if (!isGenerating) {
        fail(
          'The golden file test/golden/$path is missing. Golden files are '
          'generated once, with AMPLIFY_GENERATE_GOLDEN=1.',
        );
      }
      await _write(path, actual);
      return;
    }
    if (actual != expected) {
      _channel.sink.add({'op': 'actual', 'path': path, 'contents': actual});
      await _responses.next;
    }
    expect(
      actual,
      equals(expected),
      reason:
          'The behaviour recorded in test/golden/$path changed. Golden files '
          'record the Auth plugin before the Cognito engine moved out of it; '
          'see tool/cognito_engine/README.md before changing one.',
    );
  }

  /// Runs [capture] [repeat] times and returns its first result, failing if
  /// any run encodes differently from the first. With [compareOnly], runs
  /// are compared after it reduces them, as in [expectMatches].
  Future<Object?> captureStable(
    Future<Object?> Function() capture, {
    Object? Function(Object? json)? compareOnly,
  }) async {
    String encode(Object? value) => compareOnly == null
        ? encodeGolden(value)
        : encodeGolden(compareOnly(jsonDecode(encodeGolden(value))));
    final first = await capture();
    final firstEncoded = encode(first);
    for (var run = 2; run <= repeat; run++) {
      final encoded = encode(await capture());
      expect(
        encoded,
        equals(firstEncoded),
        reason:
            'Run $run of $repeat differs from run 1, so this capture is '
            'not deterministic.',
      );
    }
    return first;
  }

  /// Closes the hybrid isolate.
  Future<void> close() async {
    await _channel.sink.close();
    await _responses.cancel(immediate: true);
  }
}

/// Encodes [value] as pretty JSON with sorted keys and a trailing newline,
/// the format of every golden file.
///
/// Golden values hold no doubles: the VM and the web print them differently.
String encodeGolden(Object? value) =>
    '${const JsonEncoder.withIndent('  ').convert(_sorted(value))}\n';

Object? _sorted(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final key in map.keys.map((k) => k.toString()).toList()..sort())
      key: _sorted(map[key]),
  },
  final Iterable<Object?> list => [for (final item in list) _sorted(item)],
  _ => value,
};
