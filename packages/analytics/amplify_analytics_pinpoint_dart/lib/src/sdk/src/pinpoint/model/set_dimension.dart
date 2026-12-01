// Generated with smithy-dart 0.3.2. DO NOT MODIFY.
// ignore_for_file: avoid_unused_constructor_parameters,deprecated_member_use_from_same_package,non_constant_identifier_names,prefer_initializing_formals,unnecessary_library_name

library amplify_analytics_pinpoint_dart.pinpoint.model.set_dimension; // ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:amplify_analytics_pinpoint_dart/src/sdk/src/pinpoint/model/dimension_type.dart';
import 'package:aws_common/aws_common.dart' as _i1;
import 'package:built_collection/built_collection.dart' as _i2;
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:smithy/smithy.dart' as _i3;

part 'set_dimension.g.dart';

/// Specifies the dimension type and values for a segment dimension.
abstract class SetDimension
    with _i1.AWSEquatable<SetDimension>
    implements Built<SetDimension, SetDimensionBuilder> {
  /// Specifies the dimension type and values for a segment dimension.
  factory SetDimension({DimensionType? dimensionType, List<String>? values}) {
    return _$SetDimension._(
      dimensionType: dimensionType,
      values: values == null ? null : _i2.BuiltList(values),
    );
  }

  /// Specifies the dimension type and values for a segment dimension.
  factory SetDimension.build([void Function(SetDimensionBuilder) updates]) =
      _$SetDimension;

  const SetDimension._();

  static const List<_i3.SmithySerializer<SetDimension>> serializers = [
    SetDimensionRestJson1Serializer(),
  ];

  /// The type of segment dimension to use. Valid values are: INCLUSIVE, endpoints that match the criteria are included in the segment; and, EXCLUSIVE, endpoints that match the criteria are excluded from the segment.
  DimensionType? get dimensionType;

  /// The criteria values to use for the segment dimension. Depending on the value of the DimensionType property, endpoints are included or excluded from the segment if their values match the criteria values.
  _i2.BuiltList<String>? get values;
  @override
  List<Object?> get props => [dimensionType, values];

  @override
  String toString() {
    final helper = newBuiltValueToStringHelper('SetDimension')
      ..add('dimensionType', dimensionType)
      ..add('values', values);
    return helper.toString();
  }
}

class SetDimensionRestJson1Serializer
    extends _i3.StructuredSmithySerializer<SetDimension> {
  const SetDimensionRestJson1Serializer() : super('SetDimension');

  @override
  Iterable<Type> get types => const [SetDimension, _$SetDimension];

  @override
  Iterable<_i3.ShapeId> get supportedProtocols => const [
    _i3.ShapeId(namespace: 'aws.protocols', shape: 'restJson1'),
  ];

  @override
  SetDimension deserialize(
    Serializers serializers,
    Iterable<Object?> serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SetDimensionBuilder();
    final iterator = serialized.iterator;
    while (iterator.moveNext()) {
      final key = iterator.current as String;
      iterator.moveNext();
      final value = iterator.current;
      if (value == null) {
        continue;
      }
      switch (key) {
        case 'DimensionType':
          result.dimensionType =
              (serializers.deserialize(
                    value,
                    specifiedType: const FullType(DimensionType),
                  )
                  as DimensionType);
        case 'Values':
          result.values.replace(
            (serializers.deserialize(
                  value,
                  specifiedType: const FullType(_i2.BuiltList, [
                    FullType(String),
                  ]),
                )
                as _i2.BuiltList<String>),
          );
      }
    }

    return result.build();
  }

  @override
  Iterable<Object?> serialize(
    Serializers serializers,
    SetDimension object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result$ = <Object?>[];
    final SetDimension(:dimensionType, :values) = object;
    if (dimensionType != null) {
      result$
        ..add('DimensionType')
        ..add(
          serializers.serialize(
            dimensionType,
            specifiedType: const FullType(DimensionType),
          ),
        );
    }
    if (values != null) {
      result$
        ..add('Values')
        ..add(
          serializers.serialize(
            values,
            specifiedType: const FullType(_i2.BuiltList, [FullType(String)]),
          ),
        );
    }
    return result$;
  }
}
