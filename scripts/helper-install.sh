#!/bin/bash
# Installs the macselect root helper as a LaunchDaemon (the script path; the app uses SMAppService.daemon).
# Compatible with /bin/bash 3.2. Absolute tool paths only, no shell evaluation of input.
# Idempotent: running it again replaces the helper and the plist and keeps an existing allowlist.
set -euo pipefail

readonly SUDO=/usr/bin/sudo
readonly LAUNCHCTL=/bin/launchctl
readonly INSTALL=/usr/bin/install
readonly CODESIGN=/usr/bin/codesign
readonly PLUTIL=/usr/bin/plutil
readonly MKTEMP=/usr/bin/mktemp
readonly RM=/bin/rm
readonly ID=/usr/bin/id

usage() {
    cat <<'EOF'
Usage: scripts/helper-install.sh [--dev] [--app <path>] [--dry-run]

Installs the root helper from a signed macselect build:
  - copies the helper to /Library/PrivilegedHelperTools/<label> (root:wheel 0755)
  - writes /Library/LaunchDaemons/<label>.plist (root:wheel 0644)
  - creates the allowlist folder (root:wheel 0755) and an empty allowlist.json (0644) if missing
  - loads the job with launchctl bootstrap (after booting out an older one)

Options:
  --dev         Dev helper local.macselect.helper.dev, allowlist in /Library/Application Support/macselect-dev
  --app <path>  App bundle that contains the helper (default: /Applications/macselect.app)
  --dry-run     Only print what would be done; changes and reads no system state
  -h, --help    Show this help

The helper must be signed with a certificate (scripts/build.sh). An ad hoc signed helper outside
the app bundle refuses every connection. sudo asks for your admin password.
EOF
}

dry_run=0
dev=0
app="/Applications/macselect.app"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dev) dev=1 ;;
        --dry-run) dry_run=1 ;;
        --app)
            [[ $# -ge 2 ]] || { echo "error: --app needs a path." >&2; exit 64; }
            app="$2"
            shift
            ;;
        -h | --help) usage; exit 0 ;;
        *) echo "error: unknown option $1. Run with --help for the options." >&2; exit 64 ;;
    esac
    shift
done

if [[ $dev -eq 1 ]]; then
    label="local.macselect.helper.dev"
    app_id="local.macselect.app.dev"
    support="/Library/Application Support/macselect-dev"
else
    label="local.macselect.helper"
    app_id="local.macselect.app"
    support="/Library/Application Support/macselect"
fi
readonly label app_id support
readonly helper_source="$app/Contents/Library/LaunchDaemons/macselect-helper"
readonly helper_target="/Library/PrivilegedHelperTools/$label"
readonly plist_target="/Library/LaunchDaemons/$label.plist"
readonly allowlist="$support/allowlist.json"

step() { echo "==> $*"; }

# Runs a system-changing command as root, or prints it with --dry-run.
as_root() {
    if [[ $dry_run -eq 1 ]]; then
        echo "[dry-run] $*"
    elif [[ $("$ID" -u) -eq 0 ]]; then
        "$@"
    else
        "$SUDO" "$@"
    fi
}

die() {
    echo "error: $1" >&2
    [[ $# -ge 2 ]] && echo "hint: $2" >&2
    exit 1
}

work=""
cleanup() { [[ -n $work ]] && "$RM" -rf -- "$work"; return 0; }
trap cleanup EXIT

step "Check the helper in $app"
if [[ $dry_run -eq 1 ]]; then
    echo "[dry-run] check that $helper_source exists and is signed as $label"
else
    [[ -f $helper_source ]] || die "The helper is missing at $helper_source." "Build and sign the app with scripts/build.sh or pass --app <path>."
    "$CODESIGN" --verify --strict "$helper_source" || die "The helper signature is not valid." "Sign the build again with scripts/build.sh."
    details="$("$CODESIGN" --display --verbose=2 "$helper_source" 2>&1)"
    case "$details" in
        *"Identifier=$label"*) ;;
        *) die "The helper is not signed with the identifier $label." "Use the matching --dev or release build." ;;
    esac
fi

step "Prepare files"
if [[ $dry_run -eq 1 ]]; then
    plist_source="<temporary plist>"
    empty_allowlist="<temporary allowlist>"
else
    work="$("$MKTEMP" -d "${TMPDIR:-/tmp}/macselect-helper-install.XXXXXX")"
    plist_source="$work/$label.plist"
    empty_allowlist="$work/allowlist.json"
    "$PLUTIL" -create xml1 "$plist_source"
    "$PLUTIL" -insert Label -string "$label" "$plist_source"
    "$PLUTIL" -insert Program -string "$helper_target" "$plist_source"
    "$PLUTIL" -insert MachServices -dictionary "$plist_source"
    "$PLUTIL" -insert "MachServices.$label" -bool true "$plist_source"
    "$PLUTIL" -insert AssociatedBundleIdentifiers -array "$plist_source"
    "$PLUTIL" -insert AssociatedBundleIdentifiers -string "$app_id" -append "$plist_source"
    "$PLUTIL" -lint -s "$plist_source" || die "The generated plist is invalid." "Report this as a bug."
    printf '{"paths":[],"version":1}\n' >"$empty_allowlist"
fi
echo "plist: Label=$label Program=$helper_target MachServices=$label AssociatedBundleIdentifiers=$app_id"

step "Stop an older helper (errors mean none was loaded)"
as_root "$LAUNCHCTL" bootout "system/$label" || true

step "Install the helper to $helper_target"
as_root "$INSTALL" -d -o root -g wheel -m 0755 /Library/PrivilegedHelperTools
as_root "$INSTALL" -o root -g wheel -m 0755 "$helper_source" "$helper_target"

step "Install the allowlist folder $support"
as_root "$INSTALL" -d -o root -g wheel -m 0755 "$support"
if [[ $dry_run -eq 1 ]]; then
    echo "[dry-run] create $allowlist (root:wheel 0644) only if it does not exist"
elif [[ -e $allowlist ]]; then
    echo "Keeping the existing $allowlist"
else
    as_root "$INSTALL" -o root -g wheel -m 0644 "$empty_allowlist" "$allowlist"
fi

step "Install the launchd job $plist_target"
as_root "$INSTALL" -o root -g wheel -m 0644 "$plist_source" "$plist_target"
as_root "$LAUNCHCTL" bootstrap system "$plist_target"

step "Done"
echo "The helper $label starts on demand. Grant it Full Disk Access yourself if it should read protected files:"
echo "System Settings > Privacy & Security > Full Disk Access > + > $helper_target"
if [[ $dev -eq 1 ]]; then echo "scripts/helper-uninstall.sh --dev removes it again."; else echo "scripts/helper-uninstall.sh removes it again."; fi
