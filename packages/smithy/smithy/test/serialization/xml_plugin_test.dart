// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:built_value/serializer.dart';
import 'package:smithy/smithy.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart' hide XmlNamespace;

void main() {
  group('SmithyXmlPlugin', () {
    const plugin = SmithyXmlPlugin();
    const type = FullType.object;

    String serialize(List<Object?> object) =>
        (plugin.afterSerialize(object, type) as XmlNode).toXmlString();

    test('keeps the prefix of an attribute on the element itself', () {
      final xml = serialize([
        const XmlElementName('Element', XmlNamespace('https://example.com')),
        XmlAttribute(
          const XmlName.parts('someName', prefix: 'xsi'),
          'attrValue',
        ),
      ]);
      expect(xml, contains('xsi:someName="attrValue"'));
    });

    test('keeps the prefix of an attribute on a nested element', () {
      final nested = serialize([
        const XmlElementName('Nested', XmlNamespace('https://example.com')),
        XmlAttribute(
          const XmlName.parts('someName', prefix: 'xsi'),
          'nestedAttrValue',
        ),
      ]);
      final xml = serialize([
        const XmlElementName('Element', XmlNamespace('https://example.com')),
        const XmlElementName(
          'Nested',
          XmlNamespace('https://example.com', 'xsi'),
        ),
        XmlDocument.parse(nested).rootElement,
      ]);
      expect(xml, contains('xsi:someName="nestedAttrValue"'));
      expect(xml, contains('xmlns:xsi="https://example.com"'));
    });

    test('leaves an attribute without a prefix alone', () {
      final xml = serialize([
        const XmlElementName('Element', XmlNamespace('https://example.com')),
        XmlAttribute(const XmlName.parts('someName'), 'attrValue'),
      ]);
      expect(xml, contains('someName="attrValue"'));
      expect(xml, isNot(contains(':someName')));
    });

    test('does not emit a namespace declaration as a plain attribute', () {
      final xml = serialize([
        const XmlElementName('Element', XmlNamespace('https://example.com')),
        XmlAttribute(
          const XmlName.parts('someName', prefix: 'xsi'),
          'attrValue',
        ),
      ]);
      expect(xml, isNot(contains('xmlns="xmlns"')));
    });
  });
}
