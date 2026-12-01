#!/bin/bash
# Runs the Stage 2 system tests (plan §9, Phase T step T1): enables them with MACSELECT_SYSTEM_TESTS=1 and a
# fresh ledger, redirects all app paths with MACSELECT_HOME into $TMPDIR/macselect-test-<UUID> and always runs
# cleanup.sh afterwards, also after a failure or Ctrl-C. Phase T only, after the user's approval.
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"
# shellcheck source=lib/state.sh
source "$SCRIPT_DIR/lib/state.sh"

usage() {
    cat <<EOF
Usage: scripts/test-env/run-system-tests.sh [--build-dev] [--filter <pattern>] [--dry-run] [--help]

Sequence per test step (CLAUDE.md §7):
  scripts/test-env/snapshot.sh   ->  this script  ->  (cleanup.sh runs automatically)
  ->  scripts/test-env/verify-clean.sh

What it does:
  - requires a snapshot and refuses to start while an old ledger exists
  - creates a fresh ledger: $MS_LEDGER
  - creates the test home \$TMPDIR/macselect-test-<UUID> (recorded in the ledger first)
  - runs swift test in Packages/MacselectKit with
      MACSELECT_SYSTEM_TESTS=1, MACSELECT_TEST_LEDGER=<ledger>, MACSELECT_HOME=<test home>
    (Stage 1 and Stage 2 tests; Stage 2 uses only the keychain prefix local.macselect.test.<UUID>)
  - always runs scripts/test-env/cleanup.sh at the end

Options:
  --build-dev          Also build the dev app (Debug, bundle ID local.macselect.app.dev)
                       into .build/xcode for step T2; refuses any other bundle ID.
  --filter <pattern>   Passed to swift test --filter (e.g. HdiutilSystemTests).
  --dry-run            Print every command instead of running it; queries no system state.
  --help               Show this help.
EOF
}

ms_parse_common_flags "$@"
build_dev=0
filter=""
set -- ${MS_ARGS[@]+"${MS_ARGS[@]}"}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --build-dev) build_dev=1 ;;
        --filter)
            [[ $# -ge 2 ]] || ms_die "--filter needs a pattern." "Example: --filter KeychainSystemTests"
            filter="$2"
            shift
            ;;
        *) ms_die "Unknown argument: $1" "Run scripts/test-env/run-system-tests.sh --help for the options." ;;
    esac
    shift
done

ms_require_tool "$MS_XCRUN" "$MS_JQ" "$MS_UUIDGEN" "$MS_PLUTIL"

# MARK: - Preconditions

ms_step "Check preconditions"
if [[ ! -f "$MS_SNAPSHOT_DIR/created-at.txt" ]]; then
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        ms_info "Dry run: no snapshot yet (a real run requires scripts/test-env/snapshot.sh first)."
    else
        ms_die "No snapshot of the initial state." "Run scripts/test-env/snapshot.sh first."
    fi
fi
if [[ -s $MS_LEDGER ]]; then
    ms_die "A ledger from an earlier test still exists: $MS_LEDGER" \
        "Run scripts/test-env/cleanup.sh and scripts/test-env/verify-clean.sh first."
fi
if [[ -n ${MACSELECT_HOME:-} ]]; then
    ms_warn "Ignoring MACSELECT_HOME=$MACSELECT_HOME from the environment; the tests get their own test home."
fi

temp_root="$(ms_temp_roots | "$MS_HEAD" -n 1)"
[[ -n $temp_root ]] || ms_die "No temporary folder (TMPDIR) found." "Run the script from a normal login shell."
test_id="$("$MS_UUIDGEN")"
test_home="$temp_root/macselect-test-$test_id"
ms_is_test_path "$test_home" || ms_die "Internal error: $test_home is not a test path." "Report this bug."
case "$test_home" in
    "$MS_REAL_DATA_DIR"* | "$MS_DEV_DATA_DIR"*) ms_die "Refusing test home $test_home." "It must not point at app data." ;;
esac

# MARK: - Cleanup trap

cleanup_ran=0
run_cleanup() {
    local status=$?
    trap - EXIT INT TERM
    if [[ $cleanup_ran -eq 0 ]]; then
        cleanup_ran=1
        ms_step "Clean up (always)"
        local args=(--ledger "$MS_LEDGER")
        [[ $MS_DRY_RUN -eq 1 ]] && args+=(--dry-run)
        if ! "$SCRIPT_DIR/cleanup.sh" "${args[@]}"; then
            ms_error "Cleanup failed. Stop testing and inform the user (CLAUDE.md §7)."
            status=1
        fi
    fi
    exit "$status"
}
trap run_cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# MARK: - Ledger and test home

ms_step "Create the ledger and the test home"
if [[ $MS_DRY_RUN -eq 0 ]]; then
    "$MS_MKDIR" -p "$MS_TEST_ENV_DIR"
    : >"$MS_LEDGER"
    "$MS_CHMOD" 600 "$MS_LEDGER"
else
    ms_info "Dry run: would create the empty ledger $MS_LEDGER (mode 0600)."
fi
ms_ledger_record "$MS_LEDGER" directory macselect-home "$test_home"
ms_run "$MS_MKDIR" -m 700 -p "$test_home"

# MARK: - Dev build (optional)

if [[ $build_dev -eq 1 ]]; then
    ms_step "Build the dev app (Debug)"
    ms_ledger_record "$MS_LEDGER" app "$MS_DEV_APP_ID" "$MS_DEV_BUILD_APP"
    ms_run "$MS_XCODEBUILD" build \
        -project "$MS_PROJECT" \
        -scheme macselect \
        -configuration Debug \
        -destination 'platform=macOS,arch=arm64' \
        -derivedDataPath "$MS_XCODE_DERIVED" \
        -quiet
    if [[ $MS_DRY_RUN -eq 0 ]]; then
        bundle_id="$("$MS_PLUTIL" -extract CFBundleIdentifier raw -o - "$MS_DEV_BUILD_APP/Contents/Info.plist")"
        [[ $bundle_id == "$MS_DEV_APP_ID" ]] ||
            ms_die "The dev build has bundle ID \"$bundle_id\", not $MS_DEV_APP_ID." "Tests only run against dev builds; check the Debug build settings."
    fi
fi

# MARK: - Tests

ms_step "Run Stage 1 and Stage 2 tests"
ms_info "MACSELECT_HOME=$test_home"
ms_info "MACSELECT_TEST_LEDGER=$MS_LEDGER"
test_args=(swift test --package-path "$MS_PACKAGE_DIR" --scratch-path "$MS_SWIFTPM_SCRATCH")
[[ -n $filter ]] && test_args+=(--filter "$filter")
ms_run /usr/bin/env \
    MACSELECT_SYSTEM_TESTS=1 \
    "MACSELECT_TEST_LEDGER=$MS_LEDGER" \
    "MACSELECT_HOME=$test_home" \
    "$MS_XCRUN" "${test_args[@]}"

ms_step "Tests finished"
ms_info "cleanup.sh runs now; afterwards run scripts/test-env/verify-clean.sh and record the result in docs/test-log.md."
