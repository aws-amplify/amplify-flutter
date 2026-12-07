// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'package:built_value/serializer.dart';
import 'package:collection/collection.dart';
import 'package:smithy/smithy.dart';
import 'package:xml/xml.dart' hide XmlNamespace;

class SmithyXmlPlugin implements SerializerPlugin {
  const SmithyXmlPlugin();

  @override
  Object? beforeSerialize(Object? object, FullType specifiedType) {
    if (specifiedType.isUnspecified) {
      throw ArgumentError('XmlPlugin cannot serialize unspecified types.');
    }
    return object;
  }

  @override
  Object? afterSerialize(Object? object, FullType specifiedType) {
    if (object is XmlNode) {
      return object;
    }
    if (object is! List<Object?>) {
      return object.toString();
    }
    if (object.isEmpty) {
      return null;
    }
    // Regular XML list of key-value pairs
    if (object.length.isEven && object.none((el) => el is XmlAttribute)) {
      return _serialize(object);
    }
    final builder = XmlBuilder();
    final iterator = object.iterator..moveNext();
    final wireName = iterator.current as XmlElementName;
    final namespace = wireName.namespace;
    builder.element(
      wireName.name,
      nest: () {
        if (namespace != null) {
          builder.namespaceUri(namespace.prefix, namespace.uri);
        }
        while (iterator.moveNext()) {
          final key = iterator.current;
          if (key is XmlAttribute) {
            _attribute(
              builder,
              key.name.qualified,
              key.value,
              namespaceUri: namespace?.uri,
            );
            continue;
          }
          iterator.moveNext();
          final value = iterator.current;
          _nest(builder, key, value);
        }
      },
    );
    return builder.buildDocument().rootElement;
  }

  XmlNode _toNode(Object object) {
    if (object is XmlNode) {
      return object;
    }
    return XmlText(object.toString());
  }

  Object? _serialize(List<Object?> object) {
    final res = <XmlElement>[];
    if (object.length == 1) {
      final el = object.first;
      if (el is XmlNode) {
        return el;
      }
    }
    for (var i = 0; i < object.length; i++) {
      var key = object[i];
      final attributes = <XmlAttribute>[];
      if (key is XmlElementName) {
        if (key.namespace != null) {
          attributes.add(
            XmlAttribute(key.namespace!.xmlName, key.namespace!.uri),
          );
        }
        key = XmlName.parts(key.name);
      } else {
        if (key is! XmlName) {
          key = XmlName.parts(key as String);
        }
      }
      key as XmlName;
      var value = object[++i];
      if (value is Iterable<Object?>) {
        value = _serialize(value.toList());
      } else if (value is XmlElement) {
        value = value.children.map((child) => child.copy()).toList();
      }
      res.add(
        XmlElement(
          key,
          attributes,
          value == null
              ? const []
              : value is List<XmlNode>
              ? value
              : [_toNode(value)],
        ),
      );
    }
    return res;
  }

  /// Adds every attribute in [attributes] that is not a namespace declaration,
  /// keeping the namespace prefixes. [namespaceUri] is the URI of the element
  /// they sit on. See [_attribute].
  static void _attributes(
    XmlBuilder builder,
    List<XmlAttribute> attributes,
    String? namespaceUri,
  ) {
    for (final attr in attributes) {
      if (attr.isNamespace) {
        continue;
      }
      _attribute(
        builder,
        attr.name.qualified,
        attr.value,
        namespaceUri: namespaceUri,
      );
    }
  }

  /// [_attributes] as a value `XmlBuilder.element` nests.
  ///
  /// The attributes cannot be passed to `element` as a map, because it reads
  /// each key as a name to resolve and so drops the namespace prefixes.
  static void Function() _attributesNest(
    XmlBuilder builder,
    List<XmlAttribute> attributes,
    String? namespaceUri,
  ) =>
      () => _attributes(builder, attributes, namespaceUri);

  /// Adds the attribute [qualified] holds, keeping its namespace prefix.
  ///
  /// `XmlBuilder.attribute` resolves a name it is handed against the namespace
  /// in scope. Given a qualified name such as `xsi:someName` it drops the
  /// `xsi` prefix and binds the attribute to the default namespace instead
  /// (xml 7.2.0), so the prefix is passed separately.
  ///
  /// A prefix has to be declared before it can be used. [namespaceUri] is the
  /// URI of the element the attribute sits on, and the prefix is bound to it
  /// when it is not already in scope. A parent element that carries the real
  /// declaration drops this one again, because [_attributes] skips the
  /// attributes that are namespace declarations.
  static void _attribute(
    XmlBuilder builder,
    String qualified,
    String value, {
    String? namespaceUri,
  }) {
    final separator = qualified.indexOf(':');
    if (separator <= 0) {
      builder.attribute(qualified, value);
      return;
    }
    final prefix = qualified.substring(0, separator);
    final localName = qualified.substring(separator + 1);
    try {
      builder.attribute(localName, value, namespacePrefix: prefix);
    } on ArgumentError {
      // The prefix is not in scope, so declare it on this element first.
      if (namespaceUri == null) {
        builder.attribute(qualified, value);
        return;
      }
      builder
        ..namespaceUri(prefix, namespaceUri)
        ..attribute(localName, value, namespacePrefix: prefix);
    }
  }

  void _nest(
    XmlBuilder builder,
    Object? key,
    Object? value, [
    List<XmlAttribute> attributes = const [],
  ]) {
    String elementName;
    XmlNamespace? namespace;
    if (key is String) {
      elementName = key;
    } else {
      key as XmlElementName;
      elementName = key.name;
      namespace = key.namespace;
    }
    final namespaceUris = <String?, String?>{
      if (namespace != null) namespace.prefix: namespace.uri,
    };

    if (value is Iterable<XmlNode> || value is! Iterable<Object?>) {
      if (value is XmlElement) {
        builder.element(
          elementName,
          namespaceUris: namespaceUris,
          nest: [
            _attributesNest(builder, [
              ...attributes,
              ...value.attributes,
            ], namespace?.uri),
            ...value.children,
          ],
        );
      } else {
        builder.element(
          elementName,
          namespaceUris: namespaceUris,
          nest: [_attributesNest(builder, attributes, namespace?.uri), ?value],
        );
      }
      return;
    }

    builder.element(
      elementName,
      namespaceUris: namespaceUris,
      nest: () {
        _attributes(builder, attributes, namespace?.uri);
        final values = value.toList();
        for (var i = 0; i < values.length; i++) {
          final el = values[i];
          if (el is XmlElement) {
            _nest(builder, el.name, el.children, el.attributes);
            continue;
          }

          i++;
          _nest(builder, el, values[i]);
        }
      },
    );
  }

  /// Transforms [XmlDocument]s to lists of objects which the serializer
  /// can understand.
  @override
  Object? beforeDeserialize(Object? object, FullType specifiedType) {
    if (object is! XmlDocument) {
      if (object is! String || !object.startsWith('<')) {
        return object;
      }
      if (specifiedType == const FullType(String)) {
        return object;
      }
      try {
        object = XmlDocument.parse(object);
      } on XmlParserException {
        return object;
      } on XmlTagException {
        return object;
      }
    }
    return _deserialize(object.rootElement);
  }

  @override
  Object? afterDeserialize(Object? object, FullType specifiedType) {
    return object;
  }

  Object? _deserialize(XmlNode node) {
    if (node is XmlElement) {
      if (node.children.length == 1) {
        final child = node.children.single;
        if (child is XmlElement) {
          return [child.name.qualified, _deserialize(child)];
        } else {
          return _deserialize(child);
        }
      }
      final els = <Object?>[];
      for (final attr in node.attributes) {
        if (attr.isNamespace) {
          continue;
        } else {
          els
            ..add(attr.name.qualified)
            ..add(attr.value);
        }
      }
      for (final el in node.childElements) {
        els
          ..add(el.name.qualified)
          ..add(_deserialize(el));
      }
      return els;
    } else if (node is XmlText) {
      return node.value;
    }
    throw ArgumentError('Invalid type: ${node.runtimeType}');
  }
}

extension on XmlAttribute {
  bool get isNamespace =>
      (name.local == 'xmlns' && name.prefix == null) || name.prefix == 'xmlns';
}
