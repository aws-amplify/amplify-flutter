#!/bin/bash
# Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Gate G8: the golden fixture lock.
#
# The golden fixtures under packages/auth/amplify_auth_cognito_test/test/golden/
# record the Auth plugin's behaviour before the Cognito engine is moved out of
# it. Each Golden* directory there is pinned to its git tree hash in
# golden_lock.txt, next to this script. This check fails when:
#
#   1. a pinned directory's tree at HEAD_REF differs from its pin, so an edit,
#      an addition or a deletion of a fixture fails unless the same change
#      updates the pin;
#   2. a Golden* directory exists that golden_lock.txt does not list;
#   3. with BASE_REF given, this script or its workflow changed since the merge
#      base with BASE_REF (git diff BASE_REF...HEAD_REF), so a change cannot
#      loosen the check that judges it.
#
# Changing a fixture on purpose (a re-pin) is described in README.md.
#
#   tool/cognito_engine/check_golden_lock.sh [HEAD_REF] [BASE_REF]
#
# test_check_golden_lock.sh runs this script against a scratch repository.
set -euo pipefail

HEAD_REF="${1:-HEAD}"
BASE_REF="${2:-}"

cd "$(dirname "$0")/../.."
LOCK_FILE="tool/cognito_engine/golden_lock.txt"
GOLDEN_ROOT="packages/auth/amplify_auth_cognito_test/test/golden"
SELF_FILES=(
    "tool/cognito_engine/check_golden_lock.sh"
    ".github/workflows/auth_engine_gates.yaml"
)

status=0
if ! lock="$(git show "$HEAD_REF:$LOCK_FILE" 2> /dev/null)"; then
    echo "error: $LOCK_FILE is missing at $HEAD_REF" >&2
    exit 1
fi

pinned_dirs=()
while read -r directory pinned; do
    case "$directory" in "" | "#"*) continue ;; esac
    pinned_dirs+=("$directory")
    actual="$(git rev-parse --verify --quiet "$HEAD_REF:$directory" || echo missing)"
    if [ "$actual" != "$pinned" ]; then
        echo "error: $directory is locked (tree $pinned), but $HEAD_REF has $actual" >&2
        git diff --name-status "$pinned" "$HEAD_REF:$directory" 2> /dev/null | sed 's/^/  /' >&2 || true
        status=1
    else
        echo "golden lock: $directory unchanged ($pinned)"
    fi
done <<< "$lock"

while read -r directory; do
    [ -n "$directory" ] || continue
    listed=0
    for pinned_dir in "${pinned_dirs[@]}"; do
        [ "$pinned_dir" = "$directory" ] && listed=1
    done
    if [ "$listed" = 0 ]; then
        echo "error: $directory is not listed in $LOCK_FILE" >&2
        status=1
    fi
done < <(git ls-tree -d --name-only "$HEAD_REF:$GOLDEN_ROOT" 2> /dev/null \
    | grep '^Golden' | sed "s|^|$GOLDEN_ROOT/|")

if [ -n "$BASE_REF" ]; then
    for file in "${SELF_FILES[@]}"; do
        if git cat-file -e "$BASE_REF:$file" 2> /dev/null \
            && ! git diff --quiet "$BASE_REF...$HEAD_REF" -- "$file"; then
            echo "error: $file changed; the lock's own script and workflow are locked too" >&2
            status=1
        fi
    done
    if git cat-file -e "$BASE_REF:$LOCK_FILE" 2> /dev/null \
        && ! git diff --quiet "$BASE_REF...$HEAD_REF" -- "$LOCK_FILE"; then
        echo "notice: $LOCK_FILE changed, so this change re-pins golden fixtures." \
            "It needs the reason in its description and an auth owner's review" \
            "(tool/cognito_engine/README.md)."
    fi
fi
exit $status
