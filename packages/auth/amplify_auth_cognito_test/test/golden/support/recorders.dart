// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Recorders for what the Auth plugin does: its storage operations, its log
/// lines and its Hub events.
library;

import 'dart:async';

import 'package:amplify_core/amplify_core.dart';
import 'package:amplify_secure_storage_dart/amplify_secure_storage_dart.dart';
import 'package:smithy/smithy.dart';

import 'normalise.dart';

/// Records every read, write and delete, in order, across the secure storage
/// scopes the plugin opens.
class StorageRecorder {
  /// The operations, in the order the plugin made them.
  final List<Map<String, Object?>> ops = [];

  /// The value of each write, in order, with random values replaced by
  /// their shape.
  final List<Map<String, Object?>> writes = [];

  final Map<String, RecordingSecureStorage> _stores = {};

  /// The store for [scope]; pass this as the plugin's storage factory.
  SecureStorageInterface call(AmplifySecureStorageScope scope) => store(scope);

  /// The store for [scope].
  RecordingSecureStorage store(AmplifySecureStorageScope scope) =>
      _stores.putIfAbsent(
        scope.name,
        () => RecordingSecureStorage._(scope.name, this),
      );

  /// The plugin's own store.
  RecordingSecureStorage get auth =>
      store(AmplifySecureStorageScope.awsCognitoAuthPlugin);
}

/// A [SecureStorageInterface] over a map that records each operation.
class RecordingSecureStorage implements SecureStorageInterface {
  RecordingSecureStorage._(this.scope, this._recorder);

  /// The scope name.
  final String scope;
  final StorageRecorder _recorder;

  /// The current values, by key.
  final Map<String, String> values = {};

  /// Writes [value] without recording it, to set up a scenario.
  void seed(String key, String value) => values[key] = value;

  @override
  String? read({required String key}) {
    _recorder.ops.add({
      'op': 'read',
      'scope': scope,
      'key': key,
      'result': values.containsKey(key) ? 'hit' : 'miss',
    });
    return values[key];
  }

  @override
  void write({required String key, required String value}) {
    _recorder.ops.add({'op': 'write', 'scope': scope, 'key': key});
    _recorder.writes.add({
      'scope': scope,
      'key': key,
      'value': isRandomStoredKey(key) ? randomShape(key, value) : value,
    });
    values[key] = value;
  }

  @override
  void delete({required String key}) {
    _recorder.ops.add({'op': 'delete', 'scope': scope, 'key': key});
    values.remove(key);
  }

  /// The stored values, with random ones replaced by their shape.
  Map<String, String> snapshot() => {
    for (final MapEntry(:key, :value) in values.entries)
      key: isRandomStoredKey(key) ? randomShape(key, value) : value,
  };
}

/// Records every log line at every level, normalised.
class LogRecorder extends AWSLoggerPlugin {
  /// The log lines, in order.
  final List<Map<String, Object?>> lines = [];

  @override
  void handleLogEntry(LogEntry logEntry) {
    lines.add({
      'level': logEntry.level.name,
      'logger': logEntry.loggerName,
      'message': normaliseLogMessage(logEntry.message),
      if (logEntry.error case final error?) 'error': describeType(error),
    });
  }
}

/// Records Auth Hub events, in order.
class HubRecorder {
  HubRecorder() {
    _subscription = Amplify.Hub.listen(HubChannel.Auth, (event) {
      events.add({
        'event': event.eventName,
        if (event.payload case final user?) 'user': user.toJson(),
      });
    });
  }

  late final StreamSubscription<AuthHubEvent> _subscription;

  /// The events, in order.
  final List<Map<String, Object?>> events = [];

  /// Stops recording.
  Future<void> cancel() => _subscription.cancel();
}

/// A stable name for the type of [value]: `runtimeTypeName` where the type
/// has one, or a name written out here, since `runtimeType` is minified in
/// release builds on the web.
String describeType(Object value) => switch (value) {
  AWSDebuggable() => value.runtimeTypeName,
  UnknownSmithyHttpException() => 'UnknownSmithyHttpException',
  SmithyException() => 'SmithyException',
  AWSHttpException() => 'AWSHttpException',
  FormatException() => 'FormatException',
  StateError() => 'StateError',
  ArgumentError() => 'ArgumentError',
  UnimplementedError() => 'UnimplementedError',
  _ => value.runtimeType.toString(),
};

/// The type, message, recovery suggestion and underlying exception of
/// [error], as a golden value.
Map<String, Object?> describeError(Object error) => switch (error) {
  AmplifyException(
    :final message,
    :final recoverySuggestion,
    :final underlyingException,
  ) =>
    {
      'type': describeType(error),
      'message': normaliseText(message),
      'recoverySuggestion': ?recoverySuggestion,
      if (underlyingException != null)
        'underlyingException': describeError(underlyingException),
    },
  AmplifyError(:final message, :final recoverySuggestion) => {
    'type': describeType(error),
    'message': normaliseText(message),
    'recoverySuggestion': ?recoverySuggestion,
  },
  SmithyException(:final shapeId, :final message) => {
    'type': describeType(error),
    'shape': ?shapeId?.toString(),
    'message': ?message,
    if (error case SmithyHttpException(:final statusCode))
      'statusCode': statusCode,
  },
  _ => {'type': describeType(error), 'message': normaliseText('$error')},
};

/// [result] as its value or its error.
Object? describeResult(AWSResult<Object?, Exception> result) =>
    switch (result) {
      AWSSuccessResult(:final value) => {'value': toGoldenValue(value)},
      AWSErrorResult(:final exception) => {'error': describeError(exception)},
    };

/// [value] as a golden value: its JSON when it has one.
Object? toGoldenValue(Object? value) => switch (value) {
  null || bool() || int() => value,
  String() => value,
  AWSSerializable() => toGoldenValue(value.toJson()),
  DateTime() => value.toUtc().toIso8601String(),
  Map<Object?, Object?>() => {
    for (final MapEntry(:key, :value) in value.entries)
      '$key': toGoldenValue(value),
  },
  Iterable<Object?>() => [for (final item in value) toGoldenValue(item)],
  Enum() => value.name,
  _ => normaliseText('$value'),
};
