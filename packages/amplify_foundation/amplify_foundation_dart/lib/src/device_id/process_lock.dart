// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

/// Runs [action]. Outside Flutter there is no process-wide name server, so
/// calls are coordinated within one isolate only.
Future<T> withProcessLock<T>(String name, Future<T> Function() action) =>
    action();
