// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Flutter on mobile and desktop has `dart:ui` and `dart:isolate`; Dart on the
// VM has only `dart:isolate`.
export 'package:amplify_foundation_dart/src/device_id/process_lock.dart'
    if (dart.library.ui) 'package:amplify_foundation_dart/src/device_id/process_lock.flutter.dart';
