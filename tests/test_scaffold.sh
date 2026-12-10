#!/bin/sh
set -eu

fail() {
  printf '[FAIL] %s\n' "$1" >&2
  exit 1
}

pass() {
  printf '[PASS] %s\n' "$1"
}

# 1. Verify native C99 build artifact
[ -x bin/herdr-nav ] || fail "bin/herdr-nav is missing or not executable"
ver_c=$(./bin/herdr-nav --version)
case "$ver_c" in
  *"(c99)"*) pass "C99 binary built and prints version: $ver_c" ;;
  *"(sh)"*) pass "POSIX sh fallback built (no C compiler): $ver_c" ;;
  *) fail "Unexpected --version output: $ver_c" ;;
esac

# 2. Verify invalid direction returns exit code 2
set +e
./bin/herdr-nav diagonal >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for invalid direction, got $rc"
pass "Invalid direction rejected with exit 2"

# 3. Verify invalid zoom mode returns exit code 2
set +e
./bin/herdr-nav --zoom bogus left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for invalid zoom mode, got $rc"
pass "Invalid zoom mode rejected with exit 2"

# 4. Verify Makefile automatic POSIX sh fallback when CC is missing
make clean >/dev/null
make CC=nonexistent-cc-for-test build >/dev/null 2>&1
ver_sh=$(./bin/herdr-nav --version)
case "$ver_sh" in
  *"(sh)"*) pass "Automatic POSIX sh fallback verified: $ver_sh" ;;
  *) fail "Expected (sh) fallback version, got: $ver_sh" ;;
esac

set +e
./bin/herdr-nav diagonal >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "POSIX sh fallback expected exit 2 for invalid direction, got $rc"
pass "POSIX sh fallback rejects invalid direction with exit 2"

# 5. Restore default build
make clean >/dev/null
make build >/dev/null

# 6. Verify herdr-plugin.toml manifest contains all 4 actions
for act in 'id = "left"' 'id = "down"' 'id = "up"' 'id = "right"'; do
  grep -Fq "$act" herdr-plugin.toml || fail "herdr-plugin.toml missing $act"
done
pass "herdr-plugin.toml contains all 4 directional actions"
