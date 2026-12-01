#!/bin/bash
# Removes the installed macselect (Release) again: app, login item, root helper, Launch Services entry,
# privacy permissions and app traces; optionally keychain entries and data after confirmation.
# Only at the user's explicit request (CLAUDE.md §8); during Waves 0–3 only with --dry-run.
set -euo pipefail

# shellcheck source=lib/common.sh
source "$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/uninstall.sh [--keychain] [--data] [--yes] [--dry-run] [--help]

Always removes (if present):
  - the login item (launchd jobs of local.macselect.app in your GUI session)
  - the root helper, via scripts/helper-uninstall.sh (asks for your admin password)
  - the Launch Services registration and /Applications/macselect.app
  - privacy permissions (tccutil reset All local.macselect.app / local.macselect.cli)
  - app traces: ~/Library/Preferences/local.macselect.app.plist, Caches,
    Saved Application State, HTTPStorages, WebKit for local.macselect.app

Optional, each after a confirmation:
  --keychain  Delete macselect's keychain entries: image passwords (generic passwords,
              service local.macselect.image-password) and network share credentials
              (internet passwords, security domain local.macselect). This cannot be
              undone; without the image password your existing images cannot be opened.
  --data      Move ~/Library/Application Support/macselect (collections, settings,
              history) to the Trash.

Without --keychain/--data the script asks for both interactively.
Never touched: dev and test items, your backup images, and the signing certificate
"macselect Local Signing" (remove it in Keychain Access if you no longer need it).

Options:
  --yes       Answer yes to the confirmations.
  --dry-run   Print every command instead of running it. Queries no system state.
  --help      Show this help.
EOF
}

ms_parse_common_flags "$@"
remove_keychain=ask
remove_data=ask
for arg in ${MS_ARGS[@]+"${MS_ARGS[@]}"}; do
    case "$arg" in
        --keychain) remove_keychain=yes ;;
        --data) remove_data=yes ;;
        *) ms_die "Unknown argument: $arg" "Run scripts/uninstall.sh --help for the options." ;;
    esac
done

readonly APP_ID="$MS_RELEASE_APP_ID"
readonly DATA_DIR="$HOME/Library/Application Support/macselect"
readonly HELPER_PLIST="/Library/LaunchDaemons/$MS_RELEASE_HELPER_ID.plist"
readonly HELPER_SUPPORT="/Library/Application Support/macselect"
readonly IMAGE_PASSWORD_SERVICE="$MS_KEYCHAIN_RELEASE_PREFIX.image-password"
readonly MAX_KEYCHAIN_DELETIONS=1000

ms_require_tool "$MS_LAUNCHCTL" "$MS_TCCUTIL" "$MS_SECURITY" "$MS_DEFAULTS" "$MS_PGREP" "$MS_LSREGISTER"

failures=0
note_failure() {
    ms_warn "$1"
    failures=$((failures + 1))
}

uid="$("$MS_ID" -u)"

# MARK: - Running?

ms_step "Check that macselect is not running"
running="$(ms_query "$MS_PGREP" -f "$MS_INSTALLED_APP/Contents/MacOS/" || true)"
if [[ -n $running ]]; then
    ms_die "macselect is running." "Quit it from the menu bar (macselect > Quit) and run this script again."
fi

# MARK: - Login item

ms_step "Remove the login item"
session="$(ms_query "$MS_LAUNCHCTL" print "gui/$uid" || true)"
login_jobs="$(printf '%s\n' "$session" |
    "$MS_GREP" -o -E '[A-Za-z0-9._-]*local\.macselect\.app[A-Za-z0-9._-]*' |
    "$MS_GREP" -v -F "$MS_DEV_APP_ID" | "$MS_SORT" -u || true)"
if [[ -n $login_jobs ]]; then
    while IFS= read -r job; do
        ms_run "$MS_LAUNCHCTL" bootout "gui/$uid/$job" || note_failure "Could not stop launchd job $job."
    done <<<"$login_jobs"
else
    ms_info "No launchd job of $APP_ID in your session."
fi
ms_info "If System Settings > General > Login Items still lists macselect, it disappears with the app; otherwise switch it off there."

# MARK: - Root helper

ms_step "Remove the root helper"
helper_uninstall="$MS_SCRIPTS_DIR/helper-uninstall.sh"
if [[ -x $helper_uninstall ]]; then
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        "$helper_uninstall" --dry-run || note_failure "helper-uninstall.sh --dry-run failed."
    else
        "$helper_uninstall" || note_failure "helper-uninstall.sh failed; check its output above."
    fi
elif [[ -e $HELPER_PLIST || -e $HELPER_SUPPORT ]]; then
    ms_warn "$helper_uninstall is missing; removing the helper directly (sudo asks for your admin password)."
    ms_run "$MS_SUDO" "$MS_LAUNCHCTL" bootout "system/$MS_RELEASE_HELPER_ID" || true
    ms_run "$MS_SUDO" "$MS_RM" -f -- "$HELPER_PLIST" || note_failure "Could not remove $HELPER_PLIST."
    ms_run "$MS_SUDO" "$MS_RM" -rf -- "$HELPER_SUPPORT" || note_failure "Could not remove $HELPER_SUPPORT."
else
    ms_info "No root helper installed."
fi

# MARK: - App

ms_step "Remove $MS_INSTALLED_APP"
if [[ -e $MS_INSTALLED_APP ]]; then
    ms_run "$MS_LSREGISTER" -u "$MS_INSTALLED_APP" || note_failure "Could not unregister the app from Launch Services."
    ms_run "$MS_RM" -rf -- "$MS_INSTALLED_APP" || note_failure "Could not remove $MS_INSTALLED_APP."
else
    ms_info "Not installed."
fi

# MARK: - Privacy permissions

ms_step "Reset privacy permissions"
for id in "$APP_ID" "$MS_RELEASE_CLI_ID"; do
    ms_run "$MS_TCCUTIL" reset All "$id" >/dev/null || ms_info "Nothing to reset for $id."
done

# MARK: - App traces

ms_step "Remove app traces"
ms_run "$MS_DEFAULTS" delete "$APP_ID" >/dev/null 2>&1 || true
for trace in \
    "$HOME/Library/Preferences/$APP_ID.plist" \
    "$HOME/Library/Caches/$APP_ID" \
    "$HOME/Library/Saved Application State/$APP_ID.savedState" \
    "$HOME/Library/HTTPStorages/$APP_ID" \
    "$HOME/Library/HTTPStorages/$APP_ID.binarycookies" \
    "$HOME/Library/WebKit/$APP_ID"; do
    if [[ -e $trace ]]; then
        ms_run "$MS_RM" -rf -- "$trace" || note_failure "Could not remove $trace."
    fi
done

# MARK: - Keychain (optional)

delete_repeatedly() {
    # Deletes one matching item per call until none is left. Exit code 44 means "not found".
    local description="$1" count=0 status
    shift
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        ms_run "$@"
        ms_info "(repeated until no $description is left)"
        return 0
    fi
    while [[ $count -lt $MAX_KEYCHAIN_DELETIONS ]]; do
        status=0
        "$@" >/dev/null 2>&1 || status=$?
        if [[ $status -eq 44 ]]; then
            break
        elif [[ $status -ne 0 ]]; then
            note_failure "Deleting $description stopped with security exit code $status."
            break
        fi
        count=$((count + 1))
    done
    ms_info "Deleted $count $description."
}

ms_step "Keychain entries"
if [[ $remove_keychain == yes ]] && [[ $MS_ASSUME_YES -eq 1 || $MS_DRY_RUN -eq 1 ]]; then
    confirmed_keychain=1
elif ms_confirm "Delete macselect's image passwords and share credentials from the login keychain? This cannot be undone."; then
    confirmed_keychain=1
else
    confirmed_keychain=0
fi
if [[ $confirmed_keychain -eq 1 ]]; then
    delete_repeatedly "image passwords" \
        "$MS_SECURITY" delete-generic-password -s "$IMAGE_PASSWORD_SERVICE" "$MS_LOGIN_KEYCHAIN"
    delete_repeatedly "share credentials" \
        "$MS_SECURITY" delete-internet-password -d "$MS_KEYCHAIN_RELEASE_PREFIX" "$MS_LOGIN_KEYCHAIN"
else
    ms_info "Kept."
fi

# MARK: - Data (optional)

ms_step "Data folder $DATA_DIR"
if [[ ! -e $DATA_DIR ]]; then
    ms_info "Not present."
else
    if [[ $remove_data == yes ]] && [[ $MS_ASSUME_YES -eq 1 || $MS_DRY_RUN -eq 1 ]]; then
        confirmed_data=1
    elif ms_confirm "Move your collections, settings and history ($DATA_DIR) to the Trash?"; then
        confirmed_data=1
    else
        confirmed_data=0
    fi
    if [[ $confirmed_data -eq 1 ]]; then
        trash_target="$HOME/.Trash/macselect-$("$MS_DATE" +%Y%m%d-%H%M%S)"
        ms_run "$MS_MV" -- "$DATA_DIR" "$trash_target" || note_failure "Could not move $DATA_DIR to the Trash."
        ms_info "Moved to the Trash; empty the Trash to delete it for good."
    else
        ms_info "Kept."
    fi
fi

# MARK: - Result

if [[ $failures -gt 0 ]]; then
    ms_die "$failures step(s) failed." "Check the warnings above, fix the cause and run scripts/uninstall.sh again."
fi
ms_step "macselect is uninstalled."
