#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/sipsip.30s.sh"

assert_global_fixture() {
    local dir="$1"
    local actual
    local expected

    actual=$(global_status_from_assertions < "$dir/input.txt")
    expected=$(cat "$dir/expected.txt")
    if [ "$actual" != "$expected" ]; then
        printf 'FAIL %s: expected %s, got %s\n' \
            "$dir" "$expected" "$actual" >&2
        exit 1
    fi
}

assert_local_fixture() {
    local dir="$1"
    local tier deadline pid_valid now actual expected

    read -r tier deadline pid_valid now < "$dir/input.txt"
    actual=$(local_status "$tier" "$deadline" "$pid_valid" "$now")
    expected=$(cat "$dir/expected.txt")
    if [ "$actual" != "$expected" ]; then
        printf 'FAIL %s: expected %s, got %s\n' \
            "$dir" "$expected" "$actual" >&2
        exit 1
    fi
}

assert_local_stop_fixture() {
    local dir="$1"
    local temp_dir
    local pid tier command_line
    local expected actual

    temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/sipsip-tests.XXXXXX")
    trap 'rm -rf "$temp_dir"' EXIT
    export KILL_LOG="$temp_dir/killed-pids.txt"
    : > "$KILL_LOG"

    while read -r pid tier command_line; do
        FAKE_PS_PID="$pid" FAKE_PS_OUTPUT="$command_line" \
            stop_owned_process "$pid" "$tier" \
            "$ROOT/tests/stubs/ps" "$ROOT/tests/stubs/kill"
    done < "$dir/input.txt"

    actual=$(cat "$KILL_LOG")
    expected=$(cat "$dir/expected.txt")
    if [ "$actual" != "$expected" ]; then
        printf 'FAIL %s: expected killed PIDs %s, got %s\n' \
            "$dir" "$expected" "$actual" >&2
        exit 1
    fi
    rm -rf "$temp_dir"
    trap - EXIT
}

assert_global_fixture "$ROOT/tests/fixtures/global-display"
assert_global_fixture "$ROOT/tests/fixtures/global-system-only"
assert_local_fixture "$ROOT/tests/fixtures/local-active"
assert_local_fixture "$ROOT/tests/fixtures/local-expired"
assert_local_stop_fixture "$ROOT/tests/fixtures/local-stop"

printf '%s\n' 'PASS: SipSip mode-policy tests'
