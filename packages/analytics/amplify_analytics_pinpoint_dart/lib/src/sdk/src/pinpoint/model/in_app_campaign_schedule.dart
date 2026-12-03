// Generated with smithy-dart 0.3.2. DO NOT MODIFY.
// ignore_for_file: avoid_unused_constructor_parameters,deprecated_member_use_from_same_package,non_constant_identifier_names,prefer_initializing_formals,unnecessary_library_name

library amplify_analytics_pinpoint_dart.pinpoint.model.in_app_campaign_schedule; // ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:amplify_analytics_pinpoint_dart/src/sdk/src/pinpoint/model/campaign_event_filter.dart';
import 'package:amplify_analytics_pinpoint_dart/src/sdk/src/pinpoint/model/quiet_time.dart';
import 'package:aws_common/aws_common.dart' as _i1;
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';
import 'package:smithy/smithy.dart' as _i2;

part 'in_app_campaign_schedule.g.dart';

/// Schedule of the campaign.
abstract class InAppCampaignSchedule
    with _i1.AWSEquatable<InAppCampaignSchedule>
    implements Built<InAppCampaignSchedule, InAppCampaignScheduleBuilder> {
  /// Schedule of the campaign.
  factory InAppCampaignSchedule({
    String? endDate,
    CampaignEventFilter? eventFilter,
    QuietTime? quietTime,
  }) {
    return _$InAppCampaignSchedule._(
      endDate: endDate,
      eventFilter: eventFilter,
      quietTime: quietTime,
    );
  }

  /// Schedule of the campaign.
  factory InAppCampaignSchedule.build([
    void Function(InAppCampaignScheduleBuilder) updates,
  ]) = _$InAppCampaignSchedule;

  const InAppCampaignSchedule._();

  static const List<_i2.SmithySerializer<InAppCampaignSchedule>> serializers = [
    InAppCampaignScheduleRestJson1Serializer(),
  ];

  /// The scheduled time after which the in-app message should not be shown. Timestamp is in ISO 8601 format.
  String? get endDate;

  /// The event filter the SDK has to use to show the in-app message in the application.
  CampaignEventFilter? get eventFilter;

  /// Time during which the in-app message should not be shown to the user.
  QuietTime? get quietTime;
  @override
  List<Object?> get props => [endDate, eventFilter, quietTime];

  @override
  String toString() {
    final helper = newBuiltValueToStringHelper('InAppCampaignSchedule')
      ..add('endDate', endDate)
      ..add('eventFilter', eventFilter)
      ..add('quietTime', quietTime);
    return helper.toString();
  }
}

class InAppCampaignScheduleRestJson1Serializer
    extends _i2.StructuredSmithySerializer<InAppCampaignSchedule> {
  const InAppCampaignScheduleRestJson1Serializer()
    : super('InAppCampaignSchedule');

  @override
  Iterable<Type> get types => const [
    InAppCampaignSchedule,
    _$InAppCampaignSchedule,
  ];

  @override
  Iterable<_i2.ShapeId> get supportedProtocols => const [
    _i2.ShapeId(namespace: 'aws.protocols', shape: 'restJson1'),
  ];

  @override
  InAppCampaignSchedule deserialize(
    Serializers serializers,
    Iterable<Object?> serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = InAppCampaignScheduleBuilder();
    final iterator = serialized.iterator;
    while (iterator.moveNext()) {
      final key = iterator.current as String;
      iterator.moveNext();
      final value = iterator.current;
      if (value == null) {
        continue;
      }
      switch (key) {
        case 'EndDate':
          result.endDate =
              (serializers.deserialize(
                    value,
                    specifiedType: const FullType(String),
                  )
                  as String);
        case 'EventFilter':
          result.eventFilter.replace(
            (serializers.deserialize(
                  value,
                  specifiedType: const FullType(CampaignEventFilter),
                )
                as CampaignEventFilter),
          );
        case 'QuietTime':
          result.quietTime.replace(
            (serializers.deserialize(
                  value,
                  specifiedType: const FullType(QuietTime),
                )
                as QuietTime),
          );
      }
    }

    return result.build();
  }

  @override
  Iterable<Object?> serialize(
    Serializers serializers,
    InAppCampaignSchedule object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result$ = <Object?>[];
    final InAppCampaignSchedule(:endDate, :eventFilter, :quietTime) = object;
    if (endDate != null) {
      result$
        ..add('EndDate')
        ..add(
          serializers.serialize(endDate, specifiedType: const FullType(String)),
        );
    }
    if (eventFilter != null) {
      result$
        ..add('EventFilter')
        ..add(
          serializers.serialize(
            eventFilter,
            specifiedType: const FullType(CampaignEventFilter),
          ),
        );
    }
    if (quietTime != null) {
      result$
        ..add('QuietTime')
        ..add(
          serializers.serialize(
            quietTime,
            specifiedType: const FullType(QuietTime),
          ),
        );
    }
    return result$;
  }
}
