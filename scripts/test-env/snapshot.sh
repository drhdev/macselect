#!/bin/bash
# Captures the initial system state before a test step (plan §9). Read-only towards the system: it only queries
# (hdiutil info, mount, launchctl print, security dump-keychain without secrets, lsregister -dump, file metadata)
# and writes the result into .build/test-env/snapshot inside the project. Phase T only.
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"
# shellcheck source=lib/state.sh
source "$SCRIPT_DIR/lib/state.sh"

usage() {
    cat <<EOF
Usage: scripts/test-env/snapshot.sh [--force] [--dry-run] [--help]

Captures the state of every checkpoint in implementation plan section 9 (mounted
images, mounts, \$TMPDIR/macselect-test-*, macselect keychain items (attributes only),
launchd jobs, dev app traces, Launch Services, Xcode DerivedData, real data listing)
into:
  $MS_SNAPSHOT_DIR

Only reads system state; never changes it and never reads secrets.
Refuses to overwrite a snapshot while a ledger from an unfinished test exists.

Options:
  --force     Replace an existing snapshot (otherwise it is kept, idempotent).
  --dry-run   Print the queries instead of running them; writes nothing.
  --help      Show this help.

Environment:
  MACSELECT_TEST_ENV_DIR   Folder for snapshot, ledger and reports
                           (default: .build/test-env in the project).
EOF
}

ms_parse_common_flags "$@"
force=0
for arg in ${MS_ARGS[@]+"${MS_ARGS[@]}"}; do
    case "$arg" in
        --force) force=1 ;;
        *) ms_die "Unknown argument: $arg" "Run scripts/test-env/snapshot.sh --help for the options." ;;
    esac
done

ms_require_tool "$MS_HDIUTIL" "$MS_MOUNT" "$MS_SECURITY" "$MS_LAUNCHCTL" "$MS_LSREGISTER" "$MS_FIND" "$MS_STAT"

if [[ -s $MS_LEDGER ]]; then
    ms_die "A ledger from an unfinished test exists: $MS_LEDGER" \
        "Run scripts/test-env/cleanup.sh and scripts/test-env/verify-clean.sh first; a snapshot now would hide leftovers."
fi

if [[ -f "$MS_SNAPSHOT_DIR/created-at.txt" && $force -eq 0 ]]; then
    ms_step "Snapshot already exists: $MS_SNAPSHOT_DIR"
    ms_info "Kept. Use --force to capture a new one."
    exit 0
fi

ms_step "Capture the initial state"
if [[ $MS_DRY_RUN -eq 1 ]]; then
    ms_capture_images >/dev/null
    ms_capture_mounts >/dev/null
    ms_capture_temp >/dev/null
    ms_capture_keychain >/dev/null
    ms_capture_launchd_gui >/dev/null
    ms_capture_launchd_system >/dev/null
    ms_capture_files >/dev/null
    ms_capture_launch_services >/dev/null
    ms_capture_real_data >/dev/null
    ms_info "Dry run: would write the snapshot to $MS_SNAPSHOT_DIR."
    exit 0
fi

staging="$MS_TEST_ENV_DIR/snapshot.new"
"$MS_RM" -rf -- "$staging"
ms_capture_all "$staging"
"$MS_RM" -rf -- "$MS_SNAPSHOT_DIR"
"$MS_MV" -- "$staging" "$MS_SNAPSHOT_DIR"

ms_step "Snapshot written to $MS_SNAPSHOT_DIR"
test_items="$(ms_filter_keychain test <"$MS_SNAPSHOT_DIR/keychain.txt" | "$MS_GREP" -c . || true)"
temp_items="$("$MS_GREP" -c . "$MS_SNAPSHOT_DIR/temp.txt" || true)"
image_items=0
while IFS= read -r line; do
    [[ -n $line ]] && ms_is_test_image_line "$line" && image_items=$((image_items + 1))
done <"$MS_SNAPSHOT_DIR/images.txt"
if [[ $test_items -gt 0 || $temp_items -gt 0 || $image_items -gt 0 ]]; then
    ms_warn "The system is not clean before the test: $test_items test keychain item(s), $temp_items test temp folder(s), $image_items test image(s)."
    ms_warn "Run scripts/test-env/cleanup.sh first; verify-clean.sh will report these as leftovers."
fi
ms_info "Next: scripts/test-env/run-system-tests.sh (or the manual test step), then cleanup.sh and verify-clean.sh."
