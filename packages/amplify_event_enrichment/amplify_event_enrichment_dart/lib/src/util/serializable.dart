// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:json_annotation/json_annotation.dart';

/// Serialization options for the write-only analytics event envelope.
///
/// Consumers parse emitted JSON independently.
const zEventEnrichmentSerializable = JsonSerializable(
  fieldRename: FieldRename.snake,
  includeIfNull: false,
  explicitToJson: true,
  createFactory: false,
);
