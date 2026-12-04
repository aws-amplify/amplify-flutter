// Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:aft/aft.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Command for generating GitHub Actions workflows for all packages in the
/// repo.
class GenerateWorkflowsCommand extends AmplifyCommand {
  GenerateWorkflowsCommand() {
    argParser.addFlag(
      'set-exit-if-changed',
      defaultsTo: false,
      help: 'Return exit code 1 if there are any workflow changes.',
    );
  }

  @override
  String get name => 'workflows';

  @override
  String get description =>
      'Generate GitHub Actions workflows for repo packages';

  late final bool setExitIfChanged = argResults!['set-exit-if-changed'] as bool;

  final _dependabotDirectories = <String>{};

  final _writtenFiles = <String>{};

  late final StringBuffer _dependabotConfig = () {
    final groupPubPackages = repo.aftConfig.dependencies.keys
        .map(_dependabotGroup)
        .join('\n');
    final pinnedPubPackages = repo.aftConfig.pinned.isEmpty
        ? ''
        : '''
    ignore:
      # Ignore dependencies pinned in the global "pubspec.yaml"
${repo.aftConfig.pinned.map((pkg) => '      - dependency-name: "$pkg"').join('\n')}
''';
    return StringBuffer('''
$generatedHeader
version: 2
enable-beta-ecosystems: true
updates:
  - package-ecosystem: "github-actions"
    directory: "/"
    schedule:
      interval: "weekly"
  # The `github-actions` ecosystem only searches
  # `.github/workflows` by default.
  - package-ecosystem: "github-actions"
    directory: ".github/composite_actions"
    schedule:
      interval: "weekly"

  - package-ecosystem: "npm"
    directory: "infra"
    schedule:
      interval: "weekly"
    groups:
      cdk:
        patterns:
          - "aws-cdk"
          - "aws-cdk-lib"
          - "@aws-cdk/*"
          - "constructs"
      aws-sdk-js:
        patterns:
          - "@aws-sdk/*"
          - "@aws-crypto/*"
    ignore:
      # Ignore patch version bumps
      - dependency-name: "*"
        update-types:
          - "version-update:semver-patch"
  - package-ecosystem: "npm"
    directory: "infra-gen2"
    schedule:
      interval: "weekly"
    groups:
      cdk:
        patterns:
          - "aws-amplify"
          - "@aws-amplify/*"
          - "aws-cdk"
          - "aws-cdk-lib"
          - "constructs"
      aws-sdk-js:
        patterns:
          - "@aws-sdk/*"
          - "@aws-crypto/*"
    ignore:
      # Ignore patch version bumps
      - dependency-name: "*"
        update-types:
          - "version-update:semver-patch"
  - package-ecosystem: "pub"
    directory: "/"
    schedule:
      interval: "daily"
$pinnedPubPackages    # Group dependencies which have a constraint set in the global "pubspec.yaml"
    groups:
$groupPubPackages
''');
  }();

  String _dependabotGroup(String pkg) {
    return '''
      $pkg:
        patterns:
          - "$pkg"''';
  }

  /// Collects all dependencies (direct + transitive) for [package].
  List<PackageInfo> _collectDependencies(
    PackageInfo package, {
    required String repoRelativePath,
  }) {
    final dependentPackages = <PackageInfo>[];
    dfs(repo.getPackageGraph(includeDevDependencies: true), root: package, (
      dependent,
    ) {
      if (dependent == package || !dependent.isDevelopmentPackage) {
        return;
      }
      dependentPackages.add(dependent);
    });
    // skip aft tests which include a snapshot of the mono repo
    if (repoRelativePath.contains('snapshot')) {
      return [];
    }
    // Example packages are visited twice: once from `commandPackages` and once
    // via their parent's `example`. Dependabot requires unique directories.
    if (!_dependabotDirectories.add(repoRelativePath)) {
      return dependentPackages;
    }
    _dependabotConfig.write('''
  - package-ecosystem: "pub"
    directory: "$repoRelativePath"
    schedule:
      interval: "daily"
    ignore:
      # Ignore patch version bumps
      - dependency-name: "*"
        update-types:
          - "version-update:semver-patch"
''');
    if (dependentPackages.isNotEmpty) {
      _dependabotConfig.write('''
      # Ignore all repo packages
${dependentPackages.map((dep) => '      - dependency-name: "${dep.name}"').join('\n')}
''');
    }
    final dependabotGroups =
        {
              ...package.pubspecInfo.pubspec.dependencies.keys,
              ...package.pubspecInfo.pubspec.devDependencies.keys,
            }
            .where(repo.aftConfig.dependencies.keys.contains)
            .map(_dependabotGroup)
            .toList();
    if (dependabotGroups.isNotEmpty) {
      _dependabotConfig.write('''
    # Group dependencies which have a constraint set in the global "pubspec.yaml"
    groups:
${dependabotGroups.join('\n')}
''');
    }
    return dependentPackages;
  }

  @override
  Future<void> run() async {
    await super.run();
    for (final package in commandPackages.values) {
      // Record the hand-maintained workflow of every `custom: true` package
      // before any skip below, so the stale sweep never removes it.
      if (package.pubspecInfo.config.aft?.github?.custom ?? false) {
        _writtenFiles.add(_workflowPath(package));
      }
      final repoRelativePath = p.relative(package.path, from: rootDir.path);
      final dependentPackages = _collectDependencies(
        package,
        repoRelativePath: repoRelativePath,
      );

      if (package.pubspecInfo.pubspec.publishTo == 'none' &&
          !falsePositiveExamples.contains(package.name)) {
        continue;
      }

      await generateForPackage(
        package,
        repoRelativePath: repoRelativePath,
        dependentPackages: dependentPackages,
      );
    }

    final dependabotFile = File(
      p.join(rootDir.path, '.github', 'dependabot.yaml'),
    );
    writeWorkflowFile(dependabotFile, _dependabotConfig.toString());
    _deleteStaleWorkflows();

    if (setExitIfChanged) {
      // `git status` (unlike `git diff`) also reports untracked files, so a
      // newly generated workflow is caught too.
      final status = await repo.git.runCommand([
        'status',
        '--porcelain',
        '--untracked-files=all',
        '--',
        ...generatedPaths,
      ]);
      final changes = status.stdout as String;
      if (changes.isNotEmpty) {
        exitError(
          'Workflows are not up to date:\n$changes'
          'Run `aft generate workflows` and commit the result.',
        );
      }
    }
  }

  /// Deletes generated workflows not produced in this run.
  void _deleteStaleWorkflows() {
    final workflowsDir = Directory(
      p.join(rootDir.path, '.github', 'workflows'),
    );
    if (!workflowsDir.existsSync()) {
      return;
    }
    for (final file in workflowsDir.listSync().whereType<File>()) {
      if (_writtenFiles.contains(file.path)) {
        continue;
      }
      if (file.readAsLinesSync().firstOrNull == generatedHeader) {
        logger.info('Deleting stale workflow: ${file.path}');
        file.deleteSync();
      }
    }
  }

  /// The main workflow file for [package].
  String _workflowPath(PackageInfo package) =>
      p.join(rootDir.path, '.github', 'workflows', '${package.name}.yaml');

  /// Whether the E2E web run for [package] should also exercise `dart2wasm`.
  ///
  /// E2E tests run from a `*_example` package, but the `dart2wasm` opt-in
  /// marker (`test/wasm_smoke_test.dart`) lives in the sibling `*_test`
  /// package. Map the example to its test package by naming convention and
  /// reuse its [PackageInfo.hasWasmTest] signal.
  bool _e2eNeedsWasm(PackageInfo package) {
    if (package.hasWasmTest) return true;
    const exampleSuffix = '_example';
    if (!package.name.endsWith(exampleSuffix)) return false;
    final base = package.name.substring(
      0,
      package.name.length - exampleSuffix.length,
    );
    return repo.allPackages['${base}_test']?.hasWasmTest ?? false;
  }

  Future<void> generateForPackage(
    PackageInfo package, {
    required String repoRelativePath,
    required List<PackageInfo> dependentPackages,
  }) async {
    // Packages without a `lib/` folder generally contain only native code.
    // These packages are tested via their parent package and do not require
    // a workflow of their own.
    final libDir = Directory(p.join(package.path, 'lib'));
    if (!libDir.existsSync()) {
      return;
    }
    final workflowFilepath = _workflowPath(package);
    final workflowFile = File(workflowFilepath);
    if (package.pubspecInfo.config.aft?.github?.custom ?? false) {
      if (!workflowFile.existsSync()) {
        throw Exception(
          'Package "${package.name}" sets `custom: true` but no workflow '
          'file was found at: $workflowFilepath',
        );
      }
      return;
    }
    final isDartPackage = package.flavor == PackageFlavor.dart;

    const ddcWorkflow = 'dart_ddc.yaml';
    const dart2JsWorkflow = 'dart_dart2js.yaml';
    const dart2WasmWorkflow = 'dart_dart2wasm.yaml';
    const nativeWorkflow = 'dart_native.yaml';
    // E2E runs build the example app for the platform, so only emit a job for
    // platforms the example app targets.
    final e2eWorkflows =
        {
          'android': 'e2e_android.yaml',
          'ios': 'e2e_ios.yaml',
          if (!package.name.contains('datastore')) ...{
            'web': 'e2e_web.yaml',
            'linux': 'e2e_linux.yaml',
            'windows': 'e2e_windows.yaml',
          },
        }..removeWhere(
          (platform, _) =>
              !Directory(p.join(package.path, platform)).existsSync(),
        );

    // Determine workflows used
    final analyzeAndTestWorkflow = isDartPackage
        ? 'dart_vm.yaml'
        : 'flutter_vm.yaml';
    final needsNativeTest = isDartPackage && package.unitTestDirectory != null;
    final needsWebTest = package.pubspecInfo.pubspec.devDependencies
        .containsKey('build_test');
    // A package opts into dart2wasm browser coverage by adding a
    // `test/wasm_smoke_test.dart` file. This is additive to (not a
    // replacement for) the default dart2js web test job.
    final needsWasmTest = needsWebTest && package.hasWasmTest;
    // TODO(dnys1): Enable E2E runs for Dart packages
    final needsE2ETest =
        package.flavor == PackageFlavor.flutter &&
        package.integrationTestDirectory != null;
    final hasGoldens =
        package.flavor == PackageFlavor.flutter &&
        package.goldensTestDirectory != null;
    // Detect ffigen configurations
    const ffigenWorkflow = 'ffigen_validate.yaml';
    final ffigenConfigs = _detectFfigenConfigs(package);
    final hasFfigen = ffigenConfigs.isNotEmpty;

    final workflows = <String>[
      analyzeAndTestWorkflow,
      if (needsNativeTest) nativeWorkflow,
      if (needsWebTest) ...[ddcWorkflow, dart2JsWorkflow],
      if (needsWasmTest) dart2WasmWorkflow,
      if (needsE2ETest) ...e2eWorkflows.values,
      if (hasFfigen) ffigenWorkflow,
    ];

    // Collect all the paths for which this workflow will run. This includes
    // paths in the package itself plus any modifications in transitive
    // dependencies which could impact this.
    final workflowPaths = [
      if (needsWebTest) '.github/composite_actions/setup_firefox/action.yaml',
      ...workflows.map((workflow) => '.github/workflows/$workflow'),
      p.relative(workflowFilepath, from: rootDir.path),
      '$repoRelativePath/**/*.dart',
      '$repoRelativePath/**/*.yaml',
      '$repoRelativePath/lib/**/*',
      '$repoRelativePath/test/**/*',
    ];
    for (final dependent in dependentPackages) {
      final repoRelativePath = p.relative(dependent.path, from: rootDir.path);
      if (dependent.isLintsPackage) {
        workflowPaths.addAll([
          '$repoRelativePath/pubspec.yaml',
          '$repoRelativePath/lib/**/*.yaml',
        ]);
        continue;
      }
      workflowPaths.addAll([
        '$repoRelativePath/pubspec.yaml',
        '$repoRelativePath/lib/**/*.dart',
      ]);

      // run e2e tests (if present) when native resources change in a dependency
      if (needsE2ETest) {
        const nativeDirectories = [
          'android',
          'ios',
          'macos',
          'darwin',
          'windows',
          'linux',
          'web',
        ];
        workflowPaths.addAll([
          for (final dir in nativeDirectories)
            if (dependent.hasDirectory(dir)) '$repoRelativePath/$dir/**/*',
        ]);
      }
    }

    workflowPaths.sort();

    // Workflows which fan out to E2E tests are the heaviest consumers of the
    // shared GitHub-hosted runner pool (Android emulators, Web jobs on the
    // capped `ubuntu-latest` pool, and macOS runners for iOS). Skip those for
    // pushes to draft PRs. Package workflows without E2E tests only run
    // analyze/format/unit jobs, which are cheap and wanted while iterating, so
    // they keep running on drafts.
    //
    // `e2eWorkflows` is empty when the example app targets no E2E platform, so
    // test `needsE2ETest` against it: a package can declare integration tests
    // and still emit no E2E job, and gating that workflow would skip its
    // analyze/unit job for nothing.
    final gateOnDraftPrs = needsE2ETest && e2eWorkflows.isNotEmpty;
    final prTypes = gateOnDraftPrs ? draftGatedPullRequestTypes : '';
    final jobGate = gateOnDraftPrs ? draftGateJobCondition : '';

    // Drafts keep one E2E platform for real signal (see
    // [draftUngatedE2ePlatforms]). The `test` job has to stay ungated wherever
    // that applies: every E2E job declares `needs: [test]`, and GitHub Actions
    // skips a job whose dependency was skipped, so gating `test` would skip the
    // ungated E2E jobs along with it.
    final hasUngatedE2eJob =
        gateOnDraftPrs &&
        e2eWorkflows.keys.any(draftUngatedE2ePlatforms.contains);
    final testJobGate = hasUngatedE2eJob ? '' : jobGate;

    final workflowContents = StringBuffer('''
$generatedHeader
name: ${package.name}
on:
  push:
    branches:
      - main
      - stable
    paths:
${workflowPaths.map((path) => "      - '$path'").join('\n')}
  pull_request:
$prTypes    paths:
${workflowPaths.map((path) => "      - '$path'").join('\n')}
  schedule:
    - cron: "0 13 * * 1" # Every Monday at 06:00 PST
  workflow_dispatch:
defaults:
  run:
    shell: bash

$permissionsBlock

# Cancels in-progress job when there is another push to same ref.
# https://docs.github.com/en/actions/using-jobs/using-concurrency#example-only-cancel-in-progress-jobs-or-runs-for-the-current-workflow
concurrency:
  group: \${{ github.workflow }}-\${{ github.ref }}
  cancel-in-progress: true

jobs:
  test:
$testJobGate    uses: ./.github/workflows/$analyzeAndTestWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
''');
    if (!isDartPackage) {
      workflowContents.write('''
      has-goldens: $hasGoldens
''');
    }

    if (needsNativeTest) {
      workflowContents.write('''
  native_test:
    needs: test
$jobGate    uses: ./.github/workflows/$nativeWorkflow
    secrets: inherit 
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
''');

      if (needsWebTest) {
        workflowContents.write('''
  ddc_test:
    needs: test
$jobGate    uses: ./.github/workflows/$ddcWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
  dart2js_test:
    needs: test
$jobGate    uses: ./.github/workflows/$dart2JsWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
''');
        if (needsWasmTest) {
          workflowContents.write('''
  dart2wasm_test:
    needs: test
$jobGate    uses: ./.github/workflows/$dart2WasmWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
''');
        }
      }
    }

    if (needsE2ETest) {
      final dependsOn = [
        'test',
        if (needsNativeTest) 'native_test',
        if (needsWebTest) ...['ddc_test', 'dart2js_test'],
        if (needsWasmTest) 'dart2wasm_test',
      ];
      final needsAwsConfig = File(
        p.join(package.path, 'tool', 'pull_test_backend.sh'),
      ).existsSync();
      final e2eNeedsWasm = _e2eNeedsWasm(package);
      for (final MapEntry(key: platform, value: e2eWorkflow)
          in e2eWorkflows.entries) {
        final platformGate = draftUngatedE2ePlatforms.contains(platform)
            ? ''
            : jobGate;
        workflowContents.write('''
  e2e_${platform}_test:
    needs: [${dependsOn.join(', ')}]
$platformGate    uses: ./.github/workflows/$e2eWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
      needs-aws-config: $needsAwsConfig
''');
        // Only the web E2E workflow understands `run-wasm`, and only emit it
        // when opted in to keep the generated diff minimal for other packages.
        if (platform == 'web' && e2eNeedsWasm) {
          workflowContents.write('''
      run-wasm: true
''');
        }
      }
    }

    // Add ffigen validation jobs
    if (hasFfigen) {
      for (final MapEntry(key: os, value: configs) in ffigenConfigs.entries) {
        final osLabel = os.startsWith('macos') ? 'macos' : 'linux';
        final configFiles = configs.join(' ');
        workflowContents.write('''
  ffigen_${osLabel}_test:
    needs: test
$jobGate    uses: ./.github/workflows/$ffigenWorkflow
    secrets: inherit
    with:
      package-name: ${package.name}
      working-directory: $repoRelativePath
      ffigen-configs: '$configFiles'
      os: $os
''');
      }
    }

    writeWorkflowFile(workflowFile, workflowContents.toString());

    await generateAndroidUnitTestWorkflow(
      package: package,
      repoRelativePath: repoRelativePath,
    );
    await generateIosUnitTestWorkflow(
      package: package,
      repoRelativePath: repoRelativePath,
    );

    if (package.example case final examplePackage?) {
      final repoRelativePath = p.relative(
        examplePackage.path,
        from: rootDir.path,
      );
      await generateForPackage(
        examplePackage,
        repoRelativePath: repoRelativePath,
        dependentPackages: _collectDependencies(
          examplePackage,
          repoRelativePath: repoRelativePath,
        ),
      );
    }
  }

  /// If a package has Android unit tests, generate a separate workflow for them.
  ///
  // Tests are run from example/android since Android packages
  // are tested through their example apps.
  //
  // Builds are run from example for the same reason.
  Future<void> generateAndroidUnitTestWorkflow({
    required PackageInfo package,
    required String repoRelativePath,
  }) async {
    final androidPath = p.join(package.path, 'android');
    final androidDir = Directory(androidPath);
    final hasAndroidCode = androidDir.existsSync();
    if (package.flavor != PackageFlavor.flutter ||
        !hasAndroidCode ||
        package.example == null) {
      return;
    }

    _dependabotConfig.write('''
  - package-ecosystem: "gradle"
    directory: "${p.relative(androidPath, from: rootDir.path)}"
    schedule:
      interval: "weekly"
    ignore:
      # Ignore Kotlin updates since we should always match Flutter stable
      # to ensure users can have Kt versions >= Flutter stable.
      - dependency-name: "kotlin_version"
      - dependency-name: "org.jetbrains.kotlin:kotlin-gradle-plugin"
      
      # Ignore patch version bumps
      - dependency-name: "*"
        update-types:
          - "version-update:semver-patch"
    groups:
      amplify-android:
        patterns:
          - "com.amplifyframework:*"
          - "com.amazonaws:*"
      mockito:
        patterns:
          - "org.mockito:*"
''');

    final androidTestDir = Directory(p.join(androidDir.path, 'src', 'test'));
    final exampleAndroidDir = Directory(
      p.join(package.path, 'example', 'android'),
    );
    final hasAndroidTests =
        androidTestDir.existsSync() && exampleAndroidDir.existsSync();
    final androidWorkflowFilepath = p.join(
      rootDir.path,
      '.github',
      'workflows',
      '${package.name}_android.yaml',
    );

    const androidWorkflow = 'flutter_android.yaml';
    final androidWorkflowPaths = [
      '.github/workflows/$androidWorkflow',
      p.relative(androidWorkflowFilepath, from: rootDir.path),
    ];
    final androidWorkflowFile = File(androidWorkflowFilepath);
    final androidWorkflowContents =
        '''
$generatedHeader
name: ${package.name} Android
on:
  push:
    branches:
      - main
      - stable
  pull_request:
$draftGatedPullRequestTypes    paths:
      - '$repoRelativePath/**/*.yaml'
      - '$repoRelativePath/android/**/*'
      - '$repoRelativePath/example/android/**/*'
${androidWorkflowPaths.map((path) => "      - '$path'").join('\n')}
  schedule:
    - cron: "0 0 * * 0" # Every Sunday at 00:00
  workflow_dispatch:
defaults:
  run:
    shell: bash
$permissionsBlock

# Cancels in-progress job when there is another push to same ref.
# https://docs.github.com/en/actions/using-jobs/using-concurrency#example-only-cancel-in-progress-jobs-or-runs-for-the-current-workflow
concurrency:
  group: \${{ github.workflow }}-\${{ github.ref }}
  cancel-in-progress: true

jobs:
  android:
$draftGateJobCondition    uses: ./.github/workflows/$androidWorkflow
    secrets: inherit
    with:
      example-directory: $repoRelativePath/example
      package-name: ${package.name}
      has-native-tests: $hasAndroidTests
''';

    writeWorkflowFile(androidWorkflowFile, androidWorkflowContents);
  }

  /// If a package has iOS code and an example, generate a workflow that builds
  /// the example for iOS and runs its unit tests when `example/ios/unit_tests`
  /// exists.
  Future<void> generateIosUnitTestWorkflow({
    required PackageInfo package,
    required String repoRelativePath,
  }) async {
    // iOS code lives in `ios/`, or in `darwin/` when the plugin sets
    // `sharedDarwinSource`.
    final hasIosCode =
        Directory(p.join(package.path, 'ios')).existsSync() ||
        Directory(p.join(package.path, 'darwin')).existsSync();
    if (package.flavor != PackageFlavor.flutter ||
        !hasIosCode ||
        package.example == null) {
      return;
    }

    final iosTestDir = Directory(
      p.join(package.path, 'example', 'ios', 'unit_tests'),
    );
    final hasIosTests = iosTestDir.existsSync();
    final workflowFilepath = p.join(
      rootDir.path,
      '.github',
      'workflows',
      '${package.name}_ios.yaml',
    );

    const iosWorkflow = 'flutter_ios.yaml';
    final iosWorkflowPaths = [
      '.github/workflows/$iosWorkflow',
      p.relative(workflowFilepath, from: rootDir.path),
    ];
    final iosWorkflowFile = File(workflowFilepath);
    final iosWorkflowContents =
        '''
$generatedHeader
name: ${package.name} iOS
on:
  push:
    branches:
      - main
      - stable
  pull_request:
$draftGatedPullRequestTypes    paths:
      - '$repoRelativePath/**/*.yaml'
      - '$repoRelativePath/ios/**/*'
      - '$repoRelativePath/example/ios/**/*'
${iosWorkflowPaths.map((path) => "      - '$path'").join('\n')}
  schedule:
    - cron: "0 0 * * 0" # Every Sunday at 00:00
  workflow_dispatch:
defaults:
  run:
    shell: bash
$permissionsBlock

# Cancels in-progress job when there is another push to same ref.
# https://docs.github.com/en/actions/using-jobs/using-concurrency#example-only-cancel-in-progress-jobs-or-runs-for-the-current-workflow
concurrency:
  group: \${{ github.workflow }}-\${{ github.ref }}
  cancel-in-progress: true

jobs:
  ios:
$draftGateJobCondition    uses: ./.github/workflows/$iosWorkflow
    secrets: inherit
    with:
      example-directory: $repoRelativePath/example
      package-name: ${package.name}
      has-native-tests: $hasIosTests
${_iosDeviceBuildPackages.contains(package.name) ? '      build-for-device: true\n' : ''}''';

    writeWorkflowFile(iosWorkflowFile, iosWorkflowContents);
  }

  /// Detects ffigen configuration files in the package directory and groups
  /// them by the OS runner needed.
  ///
  /// Returns a map of runner OS -> list of config file names.
  Map<String, List<String>> _detectFfigenConfigs(PackageInfo package) {
    final packageDir = Directory(package.path);
    final ffigenConfigFiles = packageDir
        .listSync()
        .whereType<File>()
        .where(
          (f) =>
              p.basename(f.path).startsWith('ffigen') &&
              p.basename(f.path).endsWith('.yaml'),
        )
        .toList();

    if (ffigenConfigFiles.isEmpty) {
      return {};
    }

    // Group configs by OS runner
    final configsByOs = <String, List<String>>{};
    for (final configFile in ffigenConfigFiles) {
      final configName = p.basename(configFile.path);
      final os = _ffigenConfigOs(configFile);
      configsByOs.putIfAbsent(os, () => []).add(configName);
    }

    // Sort config names within each OS group for deterministic output
    for (final configs in configsByOs.values) {
      configs.sort();
    }

    // Return with sorted keys for deterministic job ordering
    return Map.fromEntries(
      configsByOs.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  /// Determines the OS runner needed for a given ffigen config file.
  ///
  /// Checks for macOS indicators (Xcode paths, ObjC language) in the config.
  /// Defaults to `ubuntu-latest` for Linux-based configs.
  String _ffigenConfigOs(File configFile) {
    try {
      final content = configFile.readAsStringSync();
      final yaml = loadYaml(content);
      if (yaml is YamlMap) {
        // Check for ObjC language (requires macOS)
        final language = yaml['language'];
        if (language is String && language == 'objc') {
          return 'macos-26';
        }

        // Check for macOS SDK paths in headers or compiler-opts
        if (content.contains('MacOSX.platform') ||
            content.contains('MacOSX.sdk') ||
            content.contains('Xcode.app')) {
          return 'macos-26';
        }
      }
    } on Object {
      // If we can't parse the config, default to Linux
    }
    return 'ubuntu-latest';
  }

  void writeWorkflowFile(File workflowFile, String content) {
    final relativePath = p.relative(workflowFile.path, from: rootDir.path);
    final isGeneratedPath = generatedPaths.any(
      (path) => p.equals(path, relativePath) || p.isWithin(path, relativePath),
    );
    if (!isGeneratedPath) {
      throw StateError(
        '$relativePath is outside the paths checked by '
        '`--set-exit-if-changed`: $generatedPaths',
      );
    }
    _writtenFiles.add(workflowFile.path);
    if (!workflowFile.existsSync()) {
      workflowFile.createSync();
    }
    workflowFile.writeAsStringSync(content);
  }
}

/// Packages whose iOS example must be built for a device instead of the
/// simulator, because their Swift dependencies (aws-sdk-swift) use SwiftPM
/// build tool plugins that `flutter build ios --simulator` cannot build.
/// Remove entries once https://github.com/flutter/flutter/issues/195155
/// is fixed.
const _iosDeviceBuildPackages = {'amplify_face_liveness'};

/// First line of every file written by `aft generate workflows`.
const generatedHeader =
    '# Generated with aft. To update, run: `aft generate workflows`';

/// Repo-relative roots checked for drift and allowed for generated output.
const generatedPaths = ['.github/workflows', '.github/dependabot.yaml'];

const permissionsBlock = '''
# These permissions are needed to interact with GitHub's OIDC Token endpoint.
permissions:
  id-token: write
  contents: read''';

/// The `types` line emitted under the `pull_request` trigger of workflows which
/// are gated on draft PRs.
///
/// GitHub's default `pull_request` types are `opened`, `synchronize` and
/// `reopened`. `ready_for_review` MUST be listed alongside them so that a
/// gated suite fires when a PR leaves draft state — otherwise the jobs skipped
/// while the PR was a draft would never run until the next push.
///
/// This is only emitted for gated workflows. Adding it to ungated workflows
/// would queue a redundant duplicate run on `ready_for_review`, since nothing
/// was skipped for them while the PR was a draft.
const draftGatedPullRequestTypes =
    '    types: [opened, synchronize, reopened, ready_for_review]\n';

/// The job-level condition emitted on every gated job of a workflow which is
/// gated on draft PRs.
///
/// Heavy workflows (most of the E2E fan-out and the native iOS/Android
/// build-tests) consume scarce shared runner capacity, so they are skipped for
/// pushes to draft PRs. The `github.event_name` guard leaves `push`, `schedule`
/// and `workflow_dispatch` runs untouched, since `github.event.pull_request` is
/// null for those events.
///
/// Not every job in a gated workflow carries this — see
/// [draftUngatedE2ePlatforms].
const draftGateJobCondition =
    "    if: github.event_name != 'pull_request' || "
    'github.event.pull_request.draft == false\n';

/// E2E platforms which keep running on draft PRs.
///
/// Gating every E2E platform leaves a draft with no end-to-end signal at all.
/// Linux is the cheapest platform to run, so it stays ungated to catch
/// regressions early while the expensive platforms (Android emulators, macOS
/// for iOS, Windows) are deferred until the PR is marked ready for review.
///
/// A package whose E2E set does not include one of these — `amplify_datastore`
/// only runs Android and iOS — stays fully gated, since there is no cheap
/// platform to keep.
const draftUngatedE2ePlatforms = {'linux'};
