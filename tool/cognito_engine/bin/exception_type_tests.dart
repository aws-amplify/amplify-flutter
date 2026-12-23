// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

// Gate G10, report only: lists every type test on an Amplify exception type
// in the engine-bound files of amplify_auth_cognito_dart (engine_paths.txt).
//
// Today the plugin's Cognito clients convert SDK exceptions to Amplify ones,
// so engine code can catch Amplify types. Once the engine stops converting
// (PR 6a), such a test would never match; this list is what has to change,
// and from PR 6a the gate fails on any entry.
//
// A type test is an `on` clause, an `is` or `as` expression, or a pattern
// that names the type (`T()`, `T e`, `as T`). An Amplify exception type is
// `AmplifyException` or any subtype of it, including the plugin's own
// exceptions.
//
// The package must be bootstrapped (`aft bootstrap`).
//
// Usage, from the repository root:
//
//   dart run tool/cognito_engine/bin/exception_type_tests.dart

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;

const _package = 'packages/auth/amplify_auth_cognito_dart';

Future<void> main(List<String> args) async {
  final repoRoot = p.normalize(
    p.join(p.dirname(Platform.script.toFilePath()), '..', '..', '..'),
  );
  final files = engineFiles(repoRoot);
  final lib = p.join(repoRoot, _package, 'lib');
  final collection = AnalysisContextCollection(includedPaths: [lib]);
  final found = <String>[];
  final excluded = <String>[];
  for (final file in files) {
    final AnalysisContext context;
    try {
      context = collection.contextFor(file);
      // contextFor reports a file outside every context with a StateError.
      // ignore: avoid_catching_errors
    } on StateError {
      // Excluded from analysis by the package's analysis_options.yaml: the
      // generated Smithy clients, which never test for Amplify types.
      excluded.add(file);
      continue;
    }
    final session = context.currentSession;
    final result = await session.getResolvedUnit(file);
    if (result is! ResolvedUnitResult) {
      stderr.writeln('error: could not resolve $file: $result');
      exit(1);
    }
    final relative = p.relative(file, from: repoRoot);
    result.unit.accept(
      _Visitor((node, kind, type) {
        final line = result.lineInfo.getLocation(node.offset).lineNumber;
        found.add('$relative:$line: $kind ${type.getDisplayString()}');
      }),
    );
  }
  stdout
    ..writeln(
      'Amplify exception type tests in engine-bound code (G10, report only): '
      '${found.length}',
    )
    ..writeln(found.join('\n'))
    ..writeln(
      'Not analyzed (excluded by analysis_options.yaml): '
      '${excluded.length} files',
    );
}

/// The engine-bound Dart files, from engine_paths.txt, excluding generated
/// `.g.dart` files.
List<String> engineFiles(String repoRoot) {
  final lines = File(
    p.join(repoRoot, 'tool', 'cognito_engine', 'engine_paths.txt'),
  ).readAsLinesSync().where((l) => l.isNotEmpty && !l.startsWith('#'));
  final include = [
    for (final l in lines)
      if (!l.startsWith('!')) Glob(l),
  ];
  final exclude = [
    for (final l in lines)
      if (l.startsWith('!')) Glob(l.substring(1)),
  ];
  final root = Directory(p.join(repoRoot, _package, 'lib'));
  return [
    for (final entity in root.listSync(recursive: true))
      if (entity is File && entity.path.endsWith('.dart'))
        if (p.relative(entity.path, from: repoRoot) case final relative
            when !relative.endsWith('.g.dart') &&
                include.any((g) => g.matches(relative)) &&
                !exclude.any((g) => g.matches(relative)))
          entity.path,
  ]..sort();
}

bool _isAmplifyException(DartType? type) {
  if (type is! InterfaceType) return false;
  bool isRoot(InterfaceType t) =>
      t.element.name == 'AmplifyException' &&
      t.element.library.uri.toString().startsWith('package:amplify_core/');
  return isRoot(type) || type.allSupertypes.any(isRoot);
}

class _Visitor extends RecursiveAstVisitor<void> {
  _Visitor(this._report);

  final void Function(AstNode node, String kind, DartType type) _report;

  void _check(AstNode node, String kind, DartType? type) {
    if (_isAmplifyException(type)) _report(node, kind, type!);
  }

  @override
  void visitCatchClause(CatchClause node) {
    _check(node, 'on', node.exceptionType?.type);
    super.visitCatchClause(node);
  }

  @override
  void visitIsExpression(IsExpression node) {
    _check(node, node.notOperator == null ? 'is' : 'is!', node.type.type);
    super.visitIsExpression(node);
  }

  @override
  void visitAsExpression(AsExpression node) {
    _check(node, 'as', node.type.type);
    super.visitAsExpression(node);
  }

  @override
  void visitObjectPattern(ObjectPattern node) {
    _check(node, 'pattern', node.type.type);
    super.visitObjectPattern(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    _check(node, 'pattern', node.type?.type);
    super.visitDeclaredVariablePattern(node);
  }

  @override
  void visitWildcardPattern(WildcardPattern node) {
    _check(node, 'pattern', node.type?.type);
    super.visitWildcardPattern(node);
  }

  @override
  void visitCastPattern(CastPattern node) {
    _check(node, 'pattern as', node.type.type);
    super.visitCastPattern(node);
  }
}
