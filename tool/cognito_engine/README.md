# Cognito engine separation tools

Checks used while the Cognito auth logic moves out of the Auth plugin
(`amplify_auth_cognito_dart`, `amplify_auth_cognito`) into engine packages.
Each check pins today's behaviour, so that the moves change nothing they do
not say they change.

| Gate | What it checks | Where |
|---|---|---|
| G1 | The exported API of `amplify_core`, `amplify_auth_cognito_dart` and `amplify_auth_cognito` matches `api/*.api.txt` | `bin/api_snapshot.dart`, CI job "Exported API unchanged (G1)" |
| G2 to G7 | The plugin's behaviour matches the golden fixtures | `packages/auth/amplify_auth_cognito_test/test/golden/*_golden_test.dart`, run with the package's unit tests |
| G8 | No golden fixture changes unless its pin in `golden_lock.txt` changes with it | `check_golden_lock.sh`, CI job "Golden fixtures unchanged (G8)" |
| G10 | Lists type tests on Amplify exceptions in engine-bound code (`engine_paths.txt`); report only for now | `bin/exception_type_tests.dart`, in the G1 job |

The CI jobs are in `.github/workflows/auth_engine_gates.yaml`.

## Running the checks

From the repository root, after `aft bootstrap`:

```sh
(cd tool/cognito_engine && dart pub get)
dart run tool/cognito_engine/bin/api_snapshot.dart          # G1
bash tool/cognito_engine/check_golden_lock.sh               # G8
bash tool/cognito_engine/test_check_golden_lock.sh          # G8's own tests
dart run tool/cognito_engine/bin/exception_type_tests.dart  # G10
(cd packages/auth/amplify_auth_cognito_test && dart test test/golden)  # G2 to G7
```

`AMPLIFY_GOLDEN_REPEAT=20` runs every golden capture 20 times and fails if
any run differs.

## Golden fixtures

The fixtures in `packages/auth/amplify_auth_cognito_test/test/golden/Golden*/`
were generated once, with `AMPLIFY_GENERATE_GOLDEN=1`. Generation only writes
files that are missing, runs each capture 20 times and refuses to write one
that is not the same every time. It never overwrites a fixture.

| Directory | Records |
|---|---|
| `GoldenStoredFormat/` | The value of every storage write in each flow, the stored JSON of every identity provider kind and of the web UI options, and how values in earlier releases' formats read back |
| `GoldenStorageOps/` | Every storage read, write and delete, with its key, per flow |
| `GoldenErrors/` | Type, message, recovery suggestion and underlying exception of every Cognito service error and of the plugin's own errors |
| `GoldenLogs/` | Log lines (every level) and their logger names, per flow |
| `GoldenHubEvents/` | Hub events in order, per flow, with each call's result |
| `GoldenConfiguration/` | How each Gen 1 and Gen 2 input in `inputs/` is read, and its errors |

The fixtures were recorded on the VM. The same tests compare them under
dart2js and dart2wasm in a browser, except where a browser differs on
purpose; `support/platform_differences.dart` lists those comparisons and why
each is skipped there.

## Changing a golden fixture (re-pin)

A fixture changes only when the plugin's behaviour changes on purpose, for
example when a log message is reworded. Such a change is its own pull
request:

1. Change the plugin code, delete the affected fixture files, and regenerate
   them from `packages/auth/amplify_auth_cognito_test`:

   ```sh
   AMPLIFY_GENERATE_GOLDEN=1 dart test test/golden
   ```

2. Update the directory's pin in `golden_lock.txt`. After `git add`, the new
   tree hash of a directory is

   ```sh
   git write-tree --prefix=packages/auth/amplify_auth_cognito_test/test/golden/GoldenLogs/
   ```

3. Keep the pull request to the behaviour change, the fixtures and the pin.
   Its description says why the recorded behaviour changes, and an auth
   owner reviews it. The lock job prints a notice when
   `golden_lock.txt` changes.

Do not regenerate fixtures in a pull request that moves code: a move that
needs a new fixture has changed behaviour.

`check_golden_lock.sh` and the workflow are locked too: a pull request that
changes either fails the lock job, because the job runs the base branch's
copy of the script. A change to them needs an admin to merge past that
failure.
