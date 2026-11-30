// Generated with smithy-dart 0.3.2. DO NOT MODIFY.
// ignore_for_file: avoid_unused_constructor_parameters,deprecated_member_use_from_same_package,non_constant_identifier_names,prefer_initializing_formals,unnecessary_library_name

library amplify_analytics_pinpoint_dart.pinpoint.model.in_app_message_body_config; // ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:amplify_analytics_pinpoint_dart/src/sdk/src/pinpoint/model/alignment.dart';
import 'package:aws_common/aws_common.dart' as _i1;
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:smithy/smithy.dart' as _i2;

part 'in_app_message_body_config.g.dart';

/// Text config for Message Body.
abstract class InAppMessageBodyConfig
    with _i1.AWSEquatable<InAppMessageBodyConfig>
    implements Built<InAppMessageBodyConfig, InAppMessageBodyConfigBuilder> {
  /// Text config for Message Body.
  factory InAppMessageBodyConfig({
    Alignment? alignment,
    String? body,
    String? textColor,
  }) {
    return _$InAppMessageBodyConfig._(
      alignment: alignment,
      body: body,
      textColor: textColor,
    );
  }

  /// Text config for Message Body.
  factory InAppMessageBodyConfig.build([
    void Function(InAppMessageBodyConfigBuilder) updates,
  ]) = _$InAppMessageBodyConfig;

  const InAppMessageBodyConfig._();

  static const List<_i2.SmithySerializer<InAppMessageBodyConfig>> serializers =
      [InAppMessageBodyConfigRestJson1Serializer()];

  /// The alignment of the text. Valid values: LEFT, CENTER, RIGHT.
  Alignment? get alignment;

  /// Message Body.
  String? get body;

  /// The text color.
  String? get textColor;
  @override
  List<Object?> get props => [alignment, body, textColor];

  @override
  String toString() {
    final helper = newBuiltValueToStringHelper('InAppMessageBodyConfig')
      ..add('alignment', alignment)
      ..add('body', body)
      ..add('textColor', textColor);
    return helper.toString();
  }
}

class InAppMessageBodyConfigRestJson1Serializer
    extends _i2.StructuredSmithySerializer<InAppMessageBodyConfig> {
  const InAppMessageBodyConfigRestJson1Serializer()
    : super('InAppMessageBodyConfig');

  @override
  Iterable<Type> get types => const [
    InAppMessageBodyConfig,
    _$InAppMessageBodyConfig,
  ];

  @override
  Iterable<_i2.ShapeId> get supportedProtocols => const [
    _i2.ShapeId(namespace: 'aws.protocols', shape: 'restJson1'),
  ];

  @override
  InAppMessageBodyConfig deserialize(
    Serializers serializers,
    Iterable<Object?> serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = InAppMessageBodyConfigBuilder();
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
        case 'Body':
          result.body =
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
    InAppMessageBodyConfig object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result$ = <Object?>[];
    final InAppMessageBodyConfig(:alignment, :body, :textColor) = object;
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
    if (body != null) {
      result$
        ..add('Body')
        ..add(
          serializers.serialize(body, specifiedType: const FullType(String)),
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
