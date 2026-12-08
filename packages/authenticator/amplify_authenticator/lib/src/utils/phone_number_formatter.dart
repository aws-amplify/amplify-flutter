// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:amplify_authenticator/src/utils/dial_code.dart';
import 'package:phone_numbers_parser/metadata.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

final _isoCodes = {for (final isoCode in IsoCode.values) isoCode.name: isoCode};

/// Returns [phoneNumber] without a dial code or trunk prefix it repeats, or
/// unchanged where it does not read as a number [dialCode] assigns.
String nationalPhoneNumber(String phoneNumber, DialCode dialCode) {
  final isoCode = _isoCodeOf(dialCode);
  if (isoCode == null) {
    return phoneNumber;
  }
  final nationalNumber = _nationalNumberOf(phoneNumber, dialCode, isoCode);
  if (nationalNumber != null) {
    return nationalNumber;
  }
  // The parser reads a trunk prefix followed by a carrier selection code as
  // one prefix (phone_numbers_parser >=9.0.30), so 0 before a Colombian
  // mobile starting with 3 is left in place. Drop the trunk prefix alone.
  final trunkPrefix = metadataByIsoCode[isoCode]?.nationalPrefix;
  // The parser drops these before it parses, so the prefix is read past them
  final entry = phoneNumber.replaceAll(_separators, '');
  if (trunkPrefix == null ||
      trunkPrefix.isEmpty ||
      !entry.startsWith(trunkPrefix) ||
      // A caller reaching another region dials an international prefix
      // first, and its leading digit is not a trunk prefix
      _dialsInternationally(entry, isoCode)) {
    return phoneNumber;
  }
  return _nationalNumberOf(
        entry.substring(trunkPrefix.length),
        dialCode,
        isoCode,
      ) ??
      phoneNumber;
}

final _separators = RegExp(r'[\s()\-./]');

const _commonInternationalPrefix = '00';

bool _dialsInternationally(String phoneNumber, IsoCode isoCode) {
  if (phoneNumber.startsWith(_commonInternationalPrefix)) {
    return true;
  }
  final prefix = metadataByIsoCode[isoCode]?.internationalPrefix;
  if (prefix == null || prefix.isEmpty) {
    return false;
  }
  return RegExp('^(?:$prefix)').hasMatch(phoneNumber);
}

/// The national number [phoneNumber] reads as, or null where it is not a valid
/// number reached through [dialCode].
String? _nationalNumberOf(
  String phoneNumber,
  DialCode dialCode,
  IsoCode isoCode,
) {
  try {
    final parsed = PhoneNumber.parse(phoneNumber, callerCountry: isoCode);
    // A dial code may carry an area code, so the whole prefix has to match
    final prefix = '+${dialCode.value}';
    if (!parsed.isValid() || !parsed.international.startsWith(prefix)) {
      return null;
    }
    return parsed.international.substring(prefix.length);
  } on PhoneNumberException {
    return null;
  }
}

// `DialCode.dialCode` is the ISO code, suffixed with "1" where it is a keyword
IsoCode? _isoCodeOf(DialCode dialCode) {
  final name = dialCode.dialCode;
  return _isoCodes[name.length == 3 ? name.substring(0, 2) : name];
}
