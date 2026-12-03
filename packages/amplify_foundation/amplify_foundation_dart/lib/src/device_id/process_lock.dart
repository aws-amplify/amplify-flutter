// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Runs [action] without process-wide locking. Callers must serialize access
/// within each isolate.
Future<T> withProcessLock<T>(String name, Future<T> Function() action) =>
    action();
