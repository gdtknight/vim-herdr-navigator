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

# 3. Verify invalid zoom and at-edge modes return exit code 2
set +e
./bin/herdr-nav --zoom bogus left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for invalid zoom mode, got $rc"
pass "Invalid zoom mode rejected with exit 2"

set +e
./bin/herdr-nav --at-edge bogus left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for invalid at-edge mode, got $rc"
pass "Invalid at-edge mode rejected with exit 2"

set +e
./bin/herdr-nav --action bogus left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for invalid action, got $rc"

set +e
./bin/herdr-nav --action resize --amount 0 left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for zero amount, got $rc"

set +e
./bin/herdr-nav --action resize --amount 01 left >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "Expected exit 2 for leading-zero amount, got $rc"
pass "Invalid action and amount rejected with exit 2"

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

# 6. Verify herdr-plugin.toml manifest contains all 12 actions (4 nav + 4 resize + 4 swap)
for act in \
  'id = "left"' 'id = "down"' 'id = "up"' 'id = "right"' \
  'id = "resize_left"' 'id = "resize_down"' 'id = "resize_up"' 'id = "resize_right"' \
  'id = "swap_left"' 'id = "swap_down"' 'id = "swap_up"' 'id = "swap_right"'; do
  grep -Fq "$act" herdr-plugin.toml || fail "herdr-plugin.toml missing $act"
done
pass "herdr-plugin.toml contains all 12 nav/resize/swap actions"

# 7. Verify VERSION SSOT matches manifest, C99 binary, C99 fallback macro, and POSIX sh router
[ -f VERSION ] || fail "VERSION file missing"
expected_ver=$(tr -d ' \t\r\n' < VERSION)
[ -n "$expected_ver" ] || fail "VERSION file is empty"
grep -Fxq "version = \"$expected_ver\"" herdr-plugin.toml || fail "herdr-plugin.toml version does not match VERSION ($expected_ver)"
grep -Fxq "#define HERDR_NAV_VERSION \"$expected_ver\"" native/herdr_nav.c || fail "native/herdr_nav.c fallback HERDR_NAV_VERSION does not match VERSION ($expected_ver)"
ver_bin=$(./bin/herdr-nav --version)
case "$ver_bin" in
  "herdr-nav $expected_ver "*) ;;
  *) fail "bin/herdr-nav --version ($ver_bin) does not match VERSION ($expected_ver)" ;;
esac
ver_sh_script=$(sh bin/herdr-nav.sh --version)
case "$ver_sh_script" in
  "herdr-nav $expected_ver (sh)") ;;
  *) fail "bin/herdr-nav.sh --version ($ver_sh_script) does not match VERSION ($expected_ver)" ;;
esac
pass "VERSION SSOT ($expected_ver) matches manifest, C99, and POSIX sh"
