#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Tests check_golden_lock.sh in a scratch repository: an unchanged fixture
# passes, an edited, added or deleted fixture fails, an unlisted Golden*
# directory fails, a re-pin (fixture and pin changed together) passes, and a
# change to the script itself fails against a base.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

GOLDEN=packages/auth/amplify_auth_cognito_test/test/golden
cd "$SCRATCH"
git init -q
git config user.email "test@example.com"
git config user.name "Test"
mkdir -p tool/cognito_engine .github/workflows "$GOLDEN/GoldenA"
cp "$SCRIPT_DIR/check_golden_lock.sh" tool/cognito_engine/
echo "workflow" > .github/workflows/auth_engine_gates.yaml
echo '{"a": 1}' > "$GOLDEN/GoldenA/one.json"

pin() {
    git add -A
    echo "$GOLDEN/GoldenA $(git write-tree --prefix="$GOLDEN/GoldenA/")" \
        > tool/cognito_engine/golden_lock.txt
    git add -A
    git commit -qm "$1"
}

expect() {
    local want="$1" name="$2"
    shift 2
    if bash tool/cognito_engine/check_golden_lock.sh "$@" > /dev/null 2>&1; then
        got=pass
    else
        got=fail
    fi
    if [ "$got" != "$want" ]; then
        echo "FAIL: $name: expected $want, got $got" >&2
        exit 1
    fi
    echo "ok: $name ($got)"
}

pin "initial"
BASE="$(git rev-parse HEAD)"
expect pass "unchanged fixtures"

echo '{"a": 2}' > "$GOLDEN/GoldenA/one.json"
git commit -qam "edit"
expect fail "edited fixture"
git reset -q --hard "$BASE"

echo '{}' > "$GOLDEN/GoldenA/two.json"
git add -A && git commit -qm "add"
expect fail "added fixture"
git reset -q --hard "$BASE"

echo '{}' > "$GOLDEN/GoldenA/keep.json" && git rm -q "$GOLDEN/GoldenA/one.json"
git add -A && git commit -qm "delete"
expect fail "deleted fixture"
git reset -q --hard "$BASE"

mkdir -p "$GOLDEN/GoldenB" && echo '{}' > "$GOLDEN/GoldenB/one.json"
git add -A && git commit -qm "unlisted"
expect fail "unlisted Golden directory"
git reset -q --hard "$BASE"

echo '{"a": 3}' > "$GOLDEN/GoldenA/one.json"
pin "re-pin"
expect pass "re-pin of fixture and lock together" HEAD "$BASE"
git reset -q --hard "$BASE"

echo "# loosened" >> tool/cognito_engine/check_golden_lock.sh
git commit -qam "edit script"
expect fail "script changed against a base" HEAD "$BASE"
git reset -q --hard "$BASE"

echo "changed" > .github/workflows/auth_engine_gates.yaml
git commit -qam "edit workflow"
expect fail "workflow changed against a base" HEAD "$BASE"

echo "all golden lock tests passed"
