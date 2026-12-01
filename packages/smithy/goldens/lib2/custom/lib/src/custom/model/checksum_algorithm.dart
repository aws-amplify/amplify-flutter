// Generated with smithy-dart 0.3.2. DO NOT MODIFY.
// ignore_for_file: avoid_unused_constructor_parameters,deprecated_member_use_from_same_package,non_constant_identifier_names,prefer_initializing_formals,unnecessary_library_name

library custom_v2.custom.model.checksum_algorithm; // ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:smithy/smithy.dart' as _i1;

class ChecksumAlgorithm extends _i1.SmithyEnum<ChecksumAlgorithm> {
  const ChecksumAlgorithm._(super.index, super.name, super.value);

  const ChecksumAlgorithm._sdkUnknown(super.value) : super.sdkUnknown();

  static const crc32 = ChecksumAlgorithm._(0, 'CRC32', 'CRC32');

  static const crc32C = ChecksumAlgorithm._(1, 'CRC32C', 'CRC32C');

  static const crc64Nvme = ChecksumAlgorithm._(2, 'CRC64NVME', 'CRC64NVME');

  static const sha1 = ChecksumAlgorithm._(3, 'SHA1', 'SHA1');

  static const sha256 = ChecksumAlgorithm._(4, 'SHA256', 'SHA256');

  /// All values of [ChecksumAlgorithm].
  static const values = <ChecksumAlgorithm>[
    ChecksumAlgorithm.crc32,
    ChecksumAlgorithm.crc32C,
    ChecksumAlgorithm.crc64Nvme,
    ChecksumAlgorithm.sha1,
    ChecksumAlgorithm.sha256,
  ];

  static const List<_i1.SmithySerializer<ChecksumAlgorithm>> serializers = [
    _i1.SmithyEnumSerializer(
      'ChecksumAlgorithm',
      values: values,
      sdkUnknown: ChecksumAlgorithm._sdkUnknown,
      supportedProtocols: [
        _i1.ShapeId(namespace: 'aws.protocols', shape: 'restJson1'),
      ],
    ),
  ];
}

extension ChecksumAlgorithmHelpers on List<ChecksumAlgorithm> {
  /// Returns the value of [ChecksumAlgorithm] whose name matches [name].
  ///
  /// Throws a `StateError` if no matching value is found.
  ChecksumAlgorithm byName(String name) =>
      firstWhere((el) => el.name.toLowerCase() == name.toLowerCase());

  /// Returns the value of [ChecksumAlgorithm] whose value matches [value].
  ChecksumAlgorithm byValue(String value) =>
      firstWhere((el) => el.value == value);
}
