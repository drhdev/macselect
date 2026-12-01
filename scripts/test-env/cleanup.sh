#!/bin/bash
# Removes everything a test step created (plan §9): first every ledger entry in reverse order, then a sweep for
# macselect-test-* images, volumes, mounts and temp folders, local.macselect.test.* keychain items and the traces
# of the dev app and dev helper. Never touches release items or real data. Phase T only.
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"
# shellcheck source=lib/state.sh
source "$SCRIPT_DIR/lib/state.sh"

usage() {
    cat <<EOF
Usage: scripts/test-env/cleanup.sh [--ledger <file>] [--dry-run] [--help]

1. Processes the ledger in reverse order (default: $MS_LEDGER):
     image                         detach it, delete the file if it is in a test folder
     file, directory               delete it (only inside macselect-test* locations)
     mount, volume                 unmount it (only macselect-test* mount points)
     keychain-generic-password     identifier <service>/<account>, service local.macselect.test.*
     keychain-internet-password    identifier <prefix>/<user>@<url>, prefix local.macselect.test.*
     launchd, login-item           identifier = label of a .dev job (bootout in the GUI session)
     app                           path of a dev app bundle (Launch Services unregister)
2. Sweeps: attached images from test folders or on /Volumes/macselect-test*, test
   network mounts, \$TMPDIR/macselect-test-*, keychain items with prefix
   local.macselect.test., dev keychain items (local.macselect.dev) created after the
   snapshot, launchd jobs of the dev IDs, the dev helper (scripts/helper-uninstall.sh
   --dev), dev app traces in ~/Library, Launch Services entries of the dev app,
   privacy permissions of the dev IDs (tccutil reset All; an ID that was never
   registered counts as reset), Xcode DerivedData macselect-*.

Runs every step even if one fails, exits non-zero if anything could not be removed.
Idempotent: a second run finds nothing left. On success the ledger moves to
$MS_LEDGER_ARCHIVE.

Never touched: release bundle IDs (local.macselect.app, local.macselect.helper), the
release keychain prefix, ~/Library/Application Support/macselect.

Options:
  --ledger <file>   Ledger to process (default above).
  --dry-run         Print every command instead of running it; queries no system state.
  --help            Show this help.
EOF
}

ms_parse_common_flags "$@"
ledger="${MACSELECT_TEST_LEDGER:-$MS_LEDGER}"
set -- ${MS_ARGS[@]+"${MS_ARGS[@]}"}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --ledger)
            [[ $# -ge 2 ]] || ms_die "--ledger needs a file." "Example: --ledger $MS_LEDGER"
            ledger="$2"
            shift
            ;;
        *) ms_die "Unknown argument: $1" "Run scripts/test-env/cleanup.sh --help for the options." ;;
    esac
    shift
done

ms_require_tool "$MS_HDIUTIL" "$MS_DISKUTIL" "$MS_MOUNT" "$MS_SECURITY" "$MS_LAUNCHCTL" "$MS_TCCUTIL" \
    "$MS_DEFAULTS" "$MS_LSREGISTER" "$MS_JQ" "$MS_FIND"

readonly UID_NUMBER="$("$MS_ID" -u)"
readonly MAX_REPEATS=200
failures=0

note_failure() {
    ms_warn "$1"
    failures=$((failures + 1))
}

report() {
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: record in %s: %s\n' "$MS_CLEANUP_REPORT" "$1"
        return 0
    fi
    "$MS_MKDIR" -p "$MS_TEST_ENV_DIR"
    printf '%s %s\n' "$1" "$("$MS_DATE" +%s)" >>"$MS_CLEANUP_REPORT"
}

# Strips a leading /private so /var/... and /private/var/... compare equal.
canonical() {
    local path="$1"
    printf '%s\n' "${path#/private}"
}

# MARK: - Primitives

detach_device() {
    local device="$1"
    ms_run "$MS_HDIUTIL" detach "$device" -force >/dev/null || note_failure "Could not detach $device."
}

detach_image_path() {
    local wanted line image device
    wanted="$(canonical "$1")"
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        image="${line%%|*}"
        device="${line#*|}"
        device="${device%%|*}"
        if [[ $(canonical "$image") == "$wanted" && -n $device ]]; then
            detach_device "$device"
        fi
    done < <(ms_capture_images)
}

remove_test_path() {
    local path="$1"
    if ! ms_is_test_path "$path"; then
        note_failure "Refusing to delete $path: not a macselect-test location."
        return 0
    fi
    if [[ -e $path || -L $path ]]; then
        ms_run "$MS_RM" -rf -- "$path" || note_failure "Could not delete $path."
    fi
}

unmount_test_mount_point() {
    local mount_point="$1"
    case "$mount_point" in
        *macselect-test*) ;;
        *)
            note_failure "Refusing to unmount $mount_point: not a macselect-test mount."
            return 0
            ;;
    esac
    if ms_capture_mounts | "$MS_GREP" -F -q " on $mount_point ("; then
        ms_run "$MS_DISKUTIL" unmount force "$mount_point" >/dev/null || note_failure "Could not unmount $mount_point."
    fi
}

# Deletes keychain items matching the arguments, one per call, until security reports "not found" (exit 44).
delete_keychain_items() {
    local description="$1" count=0 status
    shift
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        ms_run "$MS_SECURITY" "$@" "$MS_LOGIN_KEYCHAIN"
        return 0
    fi
    while [[ $count -lt $MAX_REPEATS ]]; do
        status=0
        "$MS_SECURITY" "$@" "$MS_LOGIN_KEYCHAIN" >/dev/null 2>&1 || status=$?
        if [[ $status -eq 44 ]]; then
            break
        elif [[ $status -ne 0 ]]; then
            note_failure "Deleting $description stopped with security exit code $status."
            return 0
        fi
        count=$((count + 1))
    done
    [[ $count -gt 0 ]] && ms_info "Deleted $count item(s): $description"
    return 0
}

delete_generic_password() {
    local service="$1" account="$2"
    ms_require_test_identifier "$service"
    delete_keychain_items "$service / $account" delete-generic-password -s "$service" -a "$account"
}

delete_internet_password() {
    local domain="$1" account="$2" server="${3:-}"
    ms_require_test_identifier "$domain"
    if [[ -n $server ]]; then
        delete_keychain_items "$domain / $account@$server" delete-internet-password -d "$domain" -a "$account" -s "$server"
    else
        delete_keychain_items "$domain / $account" delete-internet-password -d "$domain" -a "$account"
    fi
}

bootout_gui_job() {
    local label="$1"
    case "$label" in
        *local.macselect.*.dev | *local.macselect.*.dev.*) ;;
        *)
            note_failure "Refusing to stop launchd job $label: not a dev job."
            return 0
            ;;
    esac
    ms_run "$MS_LAUNCHCTL" bootout "gui/$UID_NUMBER/$label" 2>/dev/null || note_failure "Could not stop launchd job $label."
}

# tccutil exits with OSStatus -10814 ("No such bundle identifier") for an ID that was never registered with
# Launch Services. Such an ID cannot hold any permission, so there is nothing to reset.
reset_privacy_permissions() {
    local id="$1" output status=0
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        ms_run "$MS_TCCUTIL" reset All "$id"
        return 0
    fi
    output="$("$MS_TCCUTIL" reset All "$id" 2>&1)" || status=$?
    if [[ $status -eq 0 ]]; then
        return 0
    fi
    if [[ $output == *-10814* || $output == *"No such bundle identifier"* ]]; then
        ms_info "$id is not registered with Launch Services; no privacy permissions to reset."
        return 0
    fi
    note_failure "tccutil reset All $id failed (exit code $status): $output"
}

# MARK: - 1. Ledger

ms_step "Process the ledger $ledger"
if [[ ! -s $ledger ]]; then
    ms_info "No ledger entries."
else
    invalid="$(ms_ledger_invalid_count "$ledger")"
    if [[ $invalid -gt 0 ]]; then
        note_failure "$invalid ledger line(s) are not valid JSON and were skipped; check $ledger by hand."
    fi
    while IFS=$'\037' read -r kind identifier path; do
        ms_info "$kind: ${identifier:-–} ${path:-}"
        case "$kind" in
            image)
                [[ -n $path ]] && detach_image_path "$path"
                [[ -n $path ]] && remove_test_path "$path"
                ;;
            file | directory)
                if [[ -n $path ]]; then remove_test_path "$path"; else note_failure "Ledger $kind entry without path."; fi
                ;;
            mount | volume)
                if [[ -n $path ]]; then unmount_test_mount_point "$path"; else note_failure "Ledger $kind entry without path."; fi
                ;;
            keychain-generic-password)
                service="${identifier%%/*}"
                account="${identifier#*/}"
                if [[ $service == "$MS_KEYCHAIN_TEST_PREFIX"* && $identifier == */* ]]; then
                    delete_generic_password "$service" "$account"
                else
                    note_failure "Refusing ledger keychain entry \"$identifier\": not a test service."
                fi
                ;;
            keychain-internet-password)
                domain="${identifier%%/*}"
                rest="${identifier#*/}"
                account="${rest%%@*}"
                if [[ $domain == "$MS_KEYCHAIN_TEST_PREFIX"* && $identifier == */*@* ]]; then
                    delete_internet_password "$domain" "$account"
                else
                    note_failure "Refusing ledger keychain entry \"$identifier\": not a test security domain."
                fi
                ;;
            launchd | login-item)
                bootout_gui_job "$identifier"
                ;;
            app)
                if [[ -n $path && $path == *.app ]]; then
                    ms_run "$MS_LSREGISTER" -u "$path" || note_failure "Could not unregister $path."
                fi
                ;;
            *)
                note_failure "Unknown ledger kind \"$kind\" ($identifier $path); remove it by hand."
                ;;
        esac
    done < <(ms_ledger_entries_reversed "$ledger")
fi

# MARK: - 2. Sweep: images and mounts

ms_step "Detach test images"
while IFS= read -r line; do
    [[ -n $line ]] || continue
    if ms_is_test_image_line "$line"; then
        device="${line#*|}"
        device="${device%%|*}"
        ms_info "${line%%|*}"
        [[ -n $device ]] && detach_device "$device"
    fi
done < <(ms_capture_images)

ms_step "Unmount test network shares and volumes"
while IFS= read -r line; do
    [[ -n $line ]] || continue
    mount_point="$(ms_mount_point_of "$line")"
    [[ -n $mount_point ]] && unmount_test_mount_point "$mount_point"
done < <(ms_capture_mounts | "$MS_GREP" -F 'macselect-test' || true)

# MARK: - Temporary files

ms_step "Delete \$TMPDIR/macselect-test-*"
while IFS= read -r path; do
    [[ -n $path ]] && remove_test_path "$path"
done < <(ms_capture_temp)

# MARK: - Keychain

ms_step "Delete test keychain items (local.macselect.test.*)"
keychain_now="$(ms_capture_keychain)"
while IFS='|' read -r class service account domain server _; do
    [[ -n $class ]] || continue
    if [[ $class == genp && $service == "$MS_KEYCHAIN_TEST_PREFIX"* ]]; then
        delete_generic_password "$service" "$account"
    elif [[ $class == inet && $domain == "$MS_KEYCHAIN_TEST_PREFIX"* ]]; then
        delete_internet_password "$domain" "$account" "$server"
    fi
done < <(printf '%s\n' "$keychain_now" | ms_filter_keychain test)

ms_step "Delete dev keychain items created after the snapshot (local.macselect.dev)"
if [[ ! -f "$MS_SNAPSHOT_DIR/keychain.txt" ]]; then
    ms_warn "No snapshot; dev keychain items are left alone. verify-clean.sh needs a snapshot anyway."
else
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        if "$MS_GREP" -F -x -q -- "$line" "$MS_SNAPSHOT_DIR/keychain.txt"; then
            continue
        fi
        IFS='|' read -r class service account domain server _ <<<"$line"
        if [[ $class == genp ]]; then
            delete_generic_password "$service" "$account"
        elif [[ $class == inet ]]; then
            delete_internet_password "$domain" "$account" "$server"
        fi
    done < <(printf '%s\n' "$keychain_now" | ms_filter_keychain dev)
fi

# MARK: - launchd and helper

ms_step "Stop launchd jobs of the dev IDs"
while IFS= read -r job; do
    case "$job" in
        *local.macselect.*.dev | *local.macselect.*.dev.*) bootout_gui_job "$job" ;;
    esac
done < <(ms_capture_launchd_gui)

ms_step "Remove the dev helper"
helper_state="$(ms_capture_launchd_system | "$MS_GREP" -F "$MS_DEV_HELPER_ID|present" || true)"
if [[ -n $helper_state || -e $MS_DEV_HELPER_PLIST || -e $MS_DEV_HELPER_SUPPORT || $MS_DRY_RUN -eq 1 ]]; then
    helper_uninstall="$MS_SCRIPTS_DIR/helper-uninstall.sh"
    if [[ -x $helper_uninstall ]]; then
        if [[ $MS_DRY_RUN -eq 1 ]]; then
            "$helper_uninstall" --dev --dry-run || note_failure "helper-uninstall.sh --dev --dry-run failed."
        else
            "$helper_uninstall" --dev || note_failure "helper-uninstall.sh --dev failed; check its output above."
        fi
    else
        ms_warn "$helper_uninstall is missing; removing the dev helper directly (sudo asks for your admin password)."
        if [[ -n $helper_state || $MS_DRY_RUN -eq 1 ]]; then
            ms_run "$MS_SUDO" "$MS_LAUNCHCTL" bootout "system/$MS_DEV_HELPER_ID" || note_failure "Could not stop system/$MS_DEV_HELPER_ID."
        fi
        if [[ -e $MS_DEV_HELPER_PLIST || $MS_DRY_RUN -eq 1 ]]; then
            ms_run "$MS_SUDO" "$MS_RM" -f -- "$MS_DEV_HELPER_PLIST" || note_failure "Could not remove $MS_DEV_HELPER_PLIST."
        fi
        if [[ -e $MS_DEV_HELPER_SUPPORT || $MS_DRY_RUN -eq 1 ]]; then
            ms_run "$MS_SUDO" "$MS_RM" -rf -- "$MS_DEV_HELPER_SUPPORT" || note_failure "Could not remove $MS_DEV_HELPER_SUPPORT."
        fi
    fi
else
    ms_info "Not installed."
fi

# MARK: - Dev app traces

ms_step "Remove traces of the dev app ($MS_DEV_APP_ID)"
ms_run "$MS_DEFAULTS" delete "$MS_DEV_APP_ID" >/dev/null 2>&1 || true
while IFS= read -r trace; do
    if [[ -e $trace || -L $trace ]]; then
        ms_run "$MS_RM" -rf -- "$trace" || note_failure "Could not remove $trace."
    fi
done < <(ms_dev_trace_paths)

ms_step "Unregister the dev app from Launch Services"
{
    printf '%s\n' "$MS_DEV_BUILD_APP"
    ms_capture_launch_services
} | "$MS_SORT" -u | while IFS= read -r app; do
    [[ -n $app ]] || continue
    # -u also drops the record of a bundle that no longer exists (e.g. a build in a removed worktree);
    # -gc does not remove such records.
    ms_run "$MS_LSREGISTER" -u "$app" || ms_warn "Could not unregister $app."
done
report "lsregister-unregister"

ms_step "Reset privacy permissions of the dev IDs"
for id in "$MS_DEV_APP_ID" "$MS_DEV_CLI_ID"; do
    reset_privacy_permissions "$id"
done
report "tccutil-reset"

ms_step "Delete Xcode DerivedData macselect-* (everything belongs in .build/)"
if [[ -d $MS_DERIVED_DATA_ROOT ]]; then
    while IFS= read -r folder; do
        [[ -n $folder ]] || continue
        case "$("$MS_BASENAME" "$folder")" in
            macselect-*) ms_run "$MS_RM" -rf -- "$folder" || note_failure "Could not delete $folder." ;;
        esac
    done < <(ms_query "$MS_FIND" "$MS_DERIVED_DATA_ROOT" -mindepth 1 -maxdepth 1 -name 'macselect-*' || true)
fi

# MARK: - Result

if [[ $failures -gt 0 ]]; then
    ms_error "Cleanup incomplete: $failures problem(s). The ledger is kept: $ledger"
    printf '       %s\n' "Stop testing, fix the cause and run cleanup.sh again (CLAUDE.md §7)." >&2
    exit 1
fi

if [[ -s $ledger ]]; then
    archived="$MS_LEDGER_ARCHIVE/$("$MS_DATE" +%Y%m%d-%H%M%S).ledger"
    ms_run "$MS_MKDIR" -p "$MS_LEDGER_ARCHIVE"
    ms_run "$MS_MV" -- "$ledger" "$archived"
fi
ms_step "Cleanup complete. Next: scripts/test-env/verify-clean.sh"
