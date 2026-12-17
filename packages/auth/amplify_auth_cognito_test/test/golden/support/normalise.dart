// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Replaces the values that change between runs (random values, times and
/// IDs) with placeholders, so golden files are deterministic.
///
/// Each rule names what it hides. Values that come from the test's mocks
/// (tokens, credentials, expirations) are left as they are.
library;

/// The stored keys whose values are random, by key suffix, with the alphabet
/// their generator draws from.
const _randomKeys = {
  // 40 random bytes, base64 (confirm_device_worker.dart).
  '.devicePassword': 'base64',
  // 24 random bytes, unpadded base64url (oauth.dart generateState).
  '.hostedUi.state': 'base64url',
  // 128 characters from the PKCE unreserved set (oauth.dart).
  '.hostedUi.codeVerifier': 'pkce',
};

/// The stored key whose value is a random UUID and the time it was made.
const _asfDeviceIdSuffix = '.asfDeviceId';

/// Whether the value stored under [key] is random.
bool isRandomStoredKey(String key) =>
    key.endsWith(_asfDeviceIdSuffix) ||
    _randomKeys.keys.any((suffix) => key.endsWith(suffix));

/// A placeholder for the random [value] stored under [key] that keeps its
/// alphabet and length, so a change of encoding or length still shows in a
/// golden file. The ASF device ID keeps its `<uuid>:<timestamp>` structure.
String randomShape(String key, String value) {
  if (key.endsWith(_asfDeviceIdSuffix)) return normaliseText(value);
  final alphabet = _randomKeys.entries
      .firstWhere((entry) => key.endsWith(entry.key))
      .value;
  return '<random $alphabet, ${value.length} chars>';
}

final _uuid = RegExp(
  '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  '[0-9a-fA-F]{12}',
);

final _rules = <(RegExp, String Function(Match))>[
  // OAuth values in URLs and parameters: state, PKCE values, auth code.
  (
    RegExp(r'\b(state|code_challenge|code_verifier|code)=[^&,\s"}]+'),
    (m) => '${m[1]}=<random>',
  ),
  // Request IDs of the ASF worker, counted per process.
  (RegExp(r'\brequestId=\d+'), (_) => 'requestId=<n>'),
  (_uuid, (_) => '<uuid>'),
  (
    RegExp(r'\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(\.\d+)?Z?'),
    (_) => '<timestamp>',
  ),
  // Epoch milliseconds (ASF payload timestamp).
  (RegExp(r'\b\d{13}\b'), (_) => '<epoch-ms>'),
  // Long hexadecimal values: SRP test vectors and derived keys. Hidden so no
  // golden file holds a key-like hex string.
  (RegExp(r'\b[0-9a-fA-F]{32,}\b'), (m) => '<hex, ${m[0]!.length} chars>'),
];

/// worker_bee lines that print a message or result: only the type is
/// recorded (see [normaliseLogMessage]).
final _workerBodyLine = RegExp(
  r'^(Got message|Sending message|Finished with result|Unexpected result|'
  r'Could not serialize message): (.*)$',
  dotAll: true,
);

/// A precondition failure, which prints the event that failed it.
final _preconditionLine = RegExp(
  r'^Precondition not met for event \((.*?)\):\n(.*)$',
  dotAll: true,
);

/// The type a message or result body names: the first identifier of its
/// `toString()`, which for these types is the class name, or of its
/// `runtimeType`, without the `_$` prefix of a generated built_value class.
String _typeName(String body) {
  final name = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*').stringMatch(body) ?? '';
  return name.startsWith(r'_$') ? name.substring(2) : name;
}

/// The log [message] as recorded in a golden file.
///
/// A worker_bee line that prints a message or result body records only its
/// prefix and the body's type, and a precondition failure records only its
/// prefix and the precondition, not the event. The fixture then does not
/// depend on how each message, result or event prints itself.
String normaliseLogMessage(String message) {
  if (_workerBodyLine.firstMatch(message) case final match?) {
    return '${match[1]}: ${_typeName(match[2]!)}';
  }
  if (_preconditionLine.firstMatch(message) case final match?) {
    return 'Precondition not met for event (<event type>):\n'
        '${normaliseText(match[2]!)}';
  }
  return normaliseText(message);
}

/// [message] with every value that changes between runs replaced.
String normaliseText(String message) {
  var result = message;
  for (final (pattern, replace) in _rules) {
    result = result.replaceAllMapped(pattern, replace);
  }
  return result;
}
