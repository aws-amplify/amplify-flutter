// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// The golden comparisons that are skipped on some platforms, and why.
///
/// The fixtures were recorded on the VM. Where a browser behaves differently
/// on purpose, the comparison is skipped there rather than recorded twice.
library;

import 'package:test/test.dart';

/// Log lines in a browser, without the workers' lines.
///
/// The workers run as web workers, which log their own start-up and messages
/// ("Spawning worker at ...", "Worker is online", "Sending message: ..."),
/// and every line logged by or about a worker (its logger name ends in
/// `Worker`) interleaves with the main thread's lines in an order that
/// differs between dart2js and dart2wasm. So in a browser the log fixtures
/// are compared without those lines.
Object? withoutWorkerLines(Object? fixture) {
  final map = fixture! as Map<String, Object?>;
  return {
    ...map,
    'logs': [
      for (final line in map['logs']! as List<Object?>)
        if (!((line! as Map<String, Object?>)['logger']! as String).endsWith(
          'Worker',
        ))
          line,
    ],
  };
}

/// Hosted UI sign-out in a browser: the sign-out page is shown last, after
/// the credentials (and the stored web UI options) are cleared, because it
/// redirects the page (sign_out_state_machine.dart). So the stored options
/// are read after they are deleted, and sign-out gets the defaults.
const browserHostedUiSignOut = {
  'browser': Skip(
    'In a browser, hosted UI sign-out runs after the stored options are '
    'cleared.',
  ),
};

/// A response body that does not parse: dart2js uses the browser's
/// `JSON.parse`, whose error message differs from the VM's.
const dart2jsJsonErrors = {
  'dart2js': Skip(
    "dart2js reports the browser's JSON.parse message for an unparsable "
    'body.',
  ),
};
