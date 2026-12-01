#!/bin/bash
# Proves that a test step left nothing behind (plan §9): captures the current state, compares it with the snapshot
# per checkpoint and exits non-zero with a clear report on any difference. Read-only towards the system.
# Phase T only.
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"
# shellcheck source=lib/state.sh
source "$SCRIPT_DIR/lib/state.sh"

usage() {
    cat <<EOF
Usage: scripts/test-env/verify-clean.sh [--dry-run] [--help]

Compares the current state with the snapshot in
  $MS_SNAPSHOT_DIR
for every checkpoint of implementation plan section 9 and prints PASS or FAIL per
checkpoint. Exits 1 if anything differs, 0 if the system is clean.

Only reads system state (hdiutil info, mount, launchctl print, security dump-keychain
without secrets, security find-*-password without -w/-g, lsregister -dump, file
metadata). Writes the report to $MS_TEST_ENV_DIR/verify-report.txt.

Not checkable by script (reported as MANUAL): the SMAppService status of the dev app
and dev helper (System Settings > General > Login Items) and the Notifications entry.

Options:
  --dry-run   Print the queries instead of running them; compares nothing.
  --help      Show this help.
EOF
}

ms_parse_common_flags "$@"
if [[ ${#MS_ARGS[@]} -gt 0 ]]; then
    ms_die "Unknown argument: ${MS_ARGS[0]}" "Run scripts/test-env/verify-clean.sh --help for the options."
fi

ms_require_tool "$MS_HDIUTIL" "$MS_MOUNT" "$MS_SECURITY" "$MS_LAUNCHCTL" "$MS_LSREGISTER" "$MS_JQ" "$MS_DIFF"

if [[ $MS_DRY_RUN -eq 1 ]]; then
    ms_step "Dry run: queries verify-clean.sh would run"
    ms_capture_images >/dev/null
    ms_capture_mounts >/dev/null
    ms_capture_temp >/dev/null
    ms_capture_keychain >/dev/null
    ms_capture_launchd_gui >/dev/null
    ms_capture_launchd_system >/dev/null
    ms_capture_files >/dev/null
    ms_capture_launch_services >/dev/null
    ms_capture_real_data >/dev/null
    ms_info "Nothing compared."
    exit 0
fi

[[ -f "$MS_SNAPSHOT_DIR/created-at.txt" ]] ||
    ms_die "No snapshot at $MS_SNAPSHOT_DIR." "Without a snapshot taken before the test, cleanliness cannot be proven. Run snapshot.sh before the next test step."

readonly SNAPSHOT_AT="$(<"$MS_SNAPSHOT_DIR/created-at.txt")"
current="$MS_TEST_ENV_DIR/current"
"$MS_RM" -rf -- "$current"
ms_capture_all "$current"

report_file="$MS_TEST_ENV_DIR/verify-report.txt"
: >"$report_file"
failed=0

say() { printf '%s\n' "$*" | "$MS_TEE" -a "$report_file"; }
pass() { say "PASS    $1"; }
fail() {
    say "FAIL    $1"
    shift
    local detail
    for detail in "$@"; do
        say "          $detail"
    done
    failed=$((failed + 1))
}
manual() { say "MANUAL  $1"; }

# Lines of $1 that are not in $2 (both files).
added_lines() {
    "$MS_GREP" -F -x -v -f "$2" "$1" 2>/dev/null || true
}
# Limits detail output to the first 20 lines of standard input.
details_of() {
    "$MS_HEAD" -n 20
}

say "macselect verify-clean $("$MS_DATE" '+%Y-%m-%d %H:%M:%S') (snapshot $("$MS_DATE" -r "$SNAPSHOT_AT" '+%Y-%m-%d %H:%M:%S'))"
say ""

# MARK: - Mounted images

leftovers=()
while IFS= read -r line; do
    [[ -n $line ]] || continue
    ms_is_test_image_line "$line" && leftovers+=("attached: ${line%%|*} (${line##*|})")
done <"$current/images.txt"
for volume in /Volumes/macselect-test*; do
    [[ -e $volume ]] && leftovers+=("volume: $volume")
done
if [[ ${#leftovers[@]} -eq 0 ]]; then
    pass "Mounted images: no images from test folders, no macselect-test* volumes"
else
    fail "Mounted images" "${leftovers[@]}"
fi

# MARK: - Network mounts

test_mounts="$("$MS_GREP" -F 'macselect-test' "$current/mounts.txt" || true)"
new_mounts="$(added_lines "$current/mounts.txt" "$MS_SNAPSHOT_DIR/mounts.txt" | "$MS_GREP" -E '\((smbfs|nfs|afpfs|webdav)' || true)"
if [[ -z $test_mounts && -z $new_mounts ]]; then
    pass "Network mounts: no test shares, no new network mounts"
else
    lines=()
    while IFS= read -r line; do [[ -n $line ]] && lines+=("$line"); done < <(printf '%s\n%s\n' "$test_mounts" "$new_mounts" | "$MS_SORT" -u)
    fail "Network mounts" ${lines[@]+"${lines[@]}"}
fi

# MARK: - Temporary files

if [[ ! -s "$current/temp.txt" ]]; then
    pass "Temporary files: no \$TMPDIR/macselect-test-*"
else
    lines=()
    while IFS= read -r line; do lines+=("$line"); done < <(details_of <"$current/temp.txt")
    fail "Temporary files" "${lines[@]}"
fi

# MARK: - Keychain

lines=()
while IFS= read -r line; do
    [[ -n $line ]] && lines+=("test item: $line")
done < <(ms_filter_keychain test <"$current/keychain.txt")

# Individual check of every keychain item in the last ledger (plan §9).
latest_ledger="$MS_LEDGER"
if [[ ! -s $latest_ledger && -d $MS_LEDGER_ARCHIVE ]]; then
    latest_ledger="$("$MS_FIND" "$MS_LEDGER_ARCHIVE" -name '*.ledger' -type f | "$MS_SORT" | "$MS_TAIL" -n 1)"
fi
checked=0
if [[ -n $latest_ledger && -s $latest_ledger ]]; then
    while IFS=$'\037' read -r kind identifier _; do
        case "$kind" in
            keychain-generic-password)
                service="${identifier%%/*}"
                account="${identifier#*/}"
                checked=$((checked + 1))
                if "$MS_SECURITY" find-generic-password -s "$service" -a "$account" "$MS_LOGIN_KEYCHAIN" >/dev/null 2>&1; then
                    lines+=("ledger item still present: generic password $service / $account")
                fi
                ;;
            keychain-internet-password)
                domain="${identifier%%/*}"
                rest="${identifier#*/}"
                account="${rest%%@*}"
                checked=$((checked + 1))
                if "$MS_SECURITY" find-internet-password -d "$domain" -a "$account" "$MS_LOGIN_KEYCHAIN" >/dev/null 2>&1; then
                    lines+=("ledger item still present: internet password $domain / $account")
                fi
                ;;
        esac
    done < <(ms_ledger_entries_reversed "$latest_ledger")
fi

new_dev="$(ms_filter_keychain dev <"$current/keychain.txt" >"$current/keychain-dev.txt"
    ms_filter_keychain dev <"$MS_SNAPSHOT_DIR/keychain.txt" >"$current/keychain-dev-before.txt"
    added_lines "$current/keychain-dev.txt" "$current/keychain-dev-before.txt")"
while IFS= read -r line; do
    [[ -n $line ]] && lines+=("new dev item: $line")
done <<<"$new_dev"

if [[ ${#lines[@]} -eq 0 ]]; then
    pass "Keychain: no local.macselect.test.* items, no new dev items ($checked ledger item(s) checked individually)"
else
    fail "Keychain" "${lines[@]}"
fi

# MARK: - launchd and login items

lines=()
while IFS= read -r job; do
    case "$job" in
        *local.macselect.*.dev | *local.macselect.*.dev.*) lines+=("launchd job in gui/$("$MS_ID" -u): $job") ;;
    esac
done <"$current/launchd-gui.txt"
if "$MS_GREP" -F -x -q "$MS_DEV_HELPER_ID|present" "$current/launchd-system.txt"; then
    lines+=("system daemon loaded: $MS_DEV_HELPER_ID")
fi
[[ -e $MS_DEV_HELPER_PLIST ]] && lines+=("file present: $MS_DEV_HELPER_PLIST")
[[ -e $MS_DEV_HELPER_SUPPORT ]] && lines+=("folder present: $MS_DEV_HELPER_SUPPORT")
if [[ ${#lines[@]} -eq 0 ]]; then
    pass "launchd / login items: no local.macselect.*.dev jobs, no $MS_DEV_HELPER_PLIST"
else
    fail "launchd / login items" "${lines[@]}"
fi
manual "SMAppService: System Settings > General > Login Items lists no \"macselect Dev\" (app and helper not registered)"

# MARK: - App traces of the dev ID

lines=()
while IFS= read -r entry; do
    [[ $entry == dev-trace\|* ]] && lines+=("present: ${entry#dev-trace|}")
done <"$current/files.txt"
if [[ ${#lines[@]} -eq 0 ]]; then
    pass "App traces of the dev ID: none in Preferences, Saved Application State, Caches, HTTPStorages, WebKit, Application Support/macselect-dev"
else
    fail "App traces of the dev ID" "${lines[@]}"
fi

# MARK: - Launch Services

lines=()
while IFS= read -r app; do
    [[ -n $app ]] && lines+=("registered: $app")
done <"$current/launch-services.txt"
if ! "$MS_GREP" -q '^lsregister-unregister ' "$MS_CLEANUP_REPORT" 2>/dev/null; then
    lines+=("cleanup.sh has not unregistered the dev app yet")
else
    last="$("$MS_GREP" '^lsregister-unregister ' "$MS_CLEANUP_REPORT" | "$MS_TAIL" -n 1 | "$MS_AWK" '{ print $2 }')"
    [[ $last -ge $SNAPSHOT_AT ]] || lines+=("the last unregistration is older than the snapshot; run cleanup.sh")
fi
if [[ ${#lines[@]} -eq 0 ]]; then
    pass "Launch Services: dev app not registered"
else
    fail "Launch Services" "${lines[@]}"
fi

# MARK: - Privacy permissions

last="$("$MS_GREP" '^tccutil-reset ' "$MS_CLEANUP_REPORT" 2>/dev/null | "$MS_TAIL" -n 1 | "$MS_AWK" '{ print $2 }' || true)"
if [[ -n $last && $last -ge $SNAPSHOT_AT ]]; then
    pass "Privacy permissions: tccutil reset All $MS_DEV_APP_ID ran after the snapshot"
else
    fail "Privacy permissions" "tccutil reset All $MS_DEV_APP_ID has not run since the snapshot; run cleanup.sh"
fi
manual "Notifications: an entry \"macselect Dev\" under System Settings > Notifications is a known leftover (announce it, note it in docs/test-log.md)"

# MARK: - Xcode

lines=()
while IFS= read -r entry; do
    [[ $entry == derived-data\|* ]] && lines+=("present: ${entry#derived-data|}")
done <"$current/files.txt"
if [[ ${#lines[@]} -eq 0 ]]; then
    pass "Xcode: no ~/Library/Developer/Xcode/DerivedData/macselect-*"
else
    fail "Xcode" "${lines[@]}"
fi

# MARK: - Real data

lines=()
if ! "$MS_DIFF" -q "$MS_SNAPSHOT_DIR/real-data.txt" "$current/real-data.txt" >/dev/null; then
    while IFS= read -r line; do lines+=("$line"); done < <("$MS_DIFF" "$MS_SNAPSHOT_DIR/real-data.txt" "$current/real-data.txt" | "$MS_GREP" -E '^[<>]' | details_of)
    lines=("~/Library/Application Support/macselect changed (< before, > now):" ${lines[@]+"${lines[@]}"})
fi
ms_filter_keychain release <"$MS_SNAPSHOT_DIR/keychain.txt" >"$current/keychain-release-before.txt"
ms_filter_keychain release <"$current/keychain.txt" >"$current/keychain-release.txt"
if ! "$MS_DIFF" -q "$current/keychain-release-before.txt" "$current/keychain-release.txt" >/dev/null; then
    lines+=("release keychain items changed (< before, > now):")
    while IFS= read -r line; do lines+=("$line"); done < <("$MS_DIFF" "$current/keychain-release-before.txt" "$current/keychain-release.txt" | "$MS_GREP" -E '^[<>]' | details_of)
fi
"$MS_GREP" -E '^release\|' "$MS_SNAPSHOT_DIR/files.txt" >"$current/release-before.txt" || true
"$MS_GREP" -E '^release\|' "$current/files.txt" >"$current/release-now.txt" || true
"$MS_GREP" -F "$MS_RELEASE_HELPER_ID|" "$MS_SNAPSHOT_DIR/launchd-system.txt" >>"$current/release-before.txt" || true
"$MS_GREP" -F "$MS_RELEASE_HELPER_ID|" "$current/launchd-system.txt" >>"$current/release-now.txt" || true
if ! "$MS_DIFF" -q "$current/release-before.txt" "$current/release-now.txt" >/dev/null; then
    lines+=("release installation changed (< before, > now):")
    while IFS= read -r line; do lines+=("$line"); done < <("$MS_DIFF" "$current/release-before.txt" "$current/release-now.txt" | "$MS_GREP" -E '^[<>]')
fi
if [[ ${#lines[@]} -eq 0 ]]; then
    pass "Real data: ~/Library/Application Support/macselect, release keychain items and release installation unchanged"
else
    fail "Real data" "${lines[@]}"
fi

# MARK: - Ledger

if [[ -s $MS_LEDGER ]]; then
    fail "Ledger" "an unprocessed ledger exists: $MS_LEDGER (cleanup.sh did not finish)"
else
    pass "Ledger: processed and archived"
fi

# MARK: - Result

say ""
if [[ $failed -gt 0 ]]; then
    say "NOT CLEAN: $failed checkpoint(s) failed. Stop testing, inform the user, clean up completely (CLAUDE.md §7)."
    say "Report: $report_file"
    exit 1
fi
say "CLEAN: every checkpoint passed. Copy this report into docs/test-log.md as proof."
say "Report: $report_file"
