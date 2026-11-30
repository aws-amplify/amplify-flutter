// Generated with smithy-dart 0.3.2. DO NOT MODIFY.
// ignore_for_file: avoid_unused_constructor_parameters,deprecated_member_use_from_same_package,non_constant_identifier_names,prefer_initializing_formals,unnecessary_library_name

library amplify_analytics_pinpoint_dart.pinpoint.model.in_app_message_header_config; // ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:amplify_analytics_pinpoint_dart/src/sdk/src/pinpoint/model/alignment.dart';
import 'package:aws_common/aws_common.dart' as _i1;
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:smithy/smithy.dart' as _i2;

part 'in_app_message_header_config.g.dart';

/// Text config for Message Header.
abstract class InAppMessageHeaderConfig
    with _i1.AWSEquatable<InAppMessageHeaderConfig>
    implements
        Built<InAppMessageHeaderConfig, InAppMessageHeaderConfigBuilder> {
  /// Text config for Message Header.
  factory InAppMessageHeaderConfig({
    Alignment? alignment,
    String? header,
    String? textColor,
  }) {
    return _$InAppMessageHeaderConfig._(
      alignment: alignment,
      header: header,
      textColor: textColor,
    );
  }

  /// Text config for Message Header.
  factory InAppMessageHeaderConfig.build([
    void Function(InAppMessageHeaderConfigBuilder) updates,
  ]) = _$InAppMessageHeaderConfig;

  const InAppMessageHeaderConfig._();

  static const List<_i2.SmithySerializer<InAppMessageHeaderConfig>>
  serializers = [InAppMessageHeaderConfigRestJson1Serializer()];

  /// The alignment of the text. Valid values: LEFT, CENTER, RIGHT.
  Alignment? get alignment;

  /// Message Header.
  String? get header;

  /// The text color.
  String? get textColor;
  @override
  List<Object?> get props => [alignment, header, textColor];

  @override
  String toString() {
    final helper = newBuiltValueToStringHelper('InAppMessageHeaderConfig')
      ..add('alignment', alignment)
      ..add('header', header)
      ..add('textColor', textColor);
    return helper.toString();
  }
}

class InAppMessageHeaderConfigRestJson1Serializer
    extends _i2.StructuredSmithySerializer<InAppMessageHeaderConfig> {
  const InAppMessageHeaderConfigRestJson1Serializer()
    : super('InAppMessageHeaderConfig');

  @override
  Iterable<Type> get types => const [
    InAppMessageHeaderConfig,
    _$InAppMessageHeaderConfig,
  ];

  @override
  Iterable<_i2.ShapeId> get supportedProtocols => const [
    _i2.ShapeId(namespace: 'aws.protocols', shape: 'restJson1'),
  ];

  @override
  InAppMessageHeaderConfig deserialize(
    Serializers serializers,
    Iterable<Object?> serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = InAppMessageHeaderConfigBuilder();
    final iterator = serialized.iterator;
    while (iterator.moveNext()) {
      final key = iterator.current as String;
      iterator.moveNext();
      final value = iterator.current;
      if (value == null) {
        continue;
      }
      switch (key) {
        case 'Alignment':
          result.alignment =
              (serializers.deserialize(
                    value,
                    specifiedType: const FullType(Alignment),
                  )
                  as Alignment);
        case 'Header':
          result.header =
              (serializers.deserialize(
                    value,
                    specifiedType: const FullType(String),
                  )
                  as String);
        case 'TextColor':
          result.textColor =
              (serializers.deserialize(
                    value,
                    specifiedType: const FullType(String),
                  )
                  as String);
      }
    }

    return result.build();
  }

  @override
  Iterable<Object?> serialize(
    Serializers serializers,
    InAppMessageHeaderConfig object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result$ = <Object?>[];
    final InAppMessageHeaderConfig(:alignment, :header, :textColor) = object;
    if (alignment != null) {
      result$
        ..add('Alignment')
        ..add(
          serializers.serialize(
            alignment,
            specifiedType: const FullType(Alignment),
          ),
        );
    }
    if (header != null) {
      result$
        ..add('Header')
        ..add(
          serializers.serialize(header, specifiedType: const FullType(String)),
        );
    }
    if (textColor != null) {
      result$
        ..add('TextColor')
        ..add(
          serializers.serialize(
            textColor,
            specifiedType: const FullType(String),
          ),
        );
    }
    return result$;
  }
}
