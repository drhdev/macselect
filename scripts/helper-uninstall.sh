#!/bin/bash
# Removes the macselect root helper installed by scripts/helper-install.sh.
# Compatible with /bin/bash 3.2. Absolute tool paths only. Idempotent: missing parts are skipped.
# A helper registered by the app (SMAppService) is removed in the app settings instead.
set -euo pipefail

readonly SUDO=/usr/bin/sudo
readonly LAUNCHCTL=/bin/launchctl
readonly RM=/bin/rm
readonly ID=/usr/bin/id

usage() {
    cat <<'EOF'
Usage: scripts/helper-uninstall.sh [--dev] [--keep-allowlist] [--dry-run]

Removes the root helper:
  - launchctl bootout system/<label>
  - /Library/LaunchDaemons/<label>.plist
  - /Library/PrivilegedHelperTools/<label>
  - the allowlist folder /Library/Application Support/macselect (or macselect-dev with --dev)

Options:
  --dev             Dev helper local.macselect.helper.dev
  --keep-allowlist  Keep the allowlist folder
  --dry-run         Only print what would be done; changes and reads no system state
  -h, --help        Show this help

sudo asks for your admin password.
EOF
}

dry_run=0
dev=0
keep_allowlist=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dev) dev=1 ;;
        --dry-run) dry_run=1 ;;
        --keep-allowlist) keep_allowlist=1 ;;
        -h | --help) usage; exit 0 ;;
        *) echo "error: unknown option $1. Run with --help for the options." >&2; exit 64 ;;
    esac
    shift
done

if [[ $dev -eq 1 ]]; then
    label="local.macselect.helper.dev"
    support="/Library/Application Support/macselect-dev"
else
    label="local.macselect.helper"
    support="/Library/Application Support/macselect"
fi
readonly label support
readonly helper_target="/Library/PrivilegedHelperTools/$label"
readonly plist_target="/Library/LaunchDaemons/$label.plist"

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

failed=0

step "Stop the helper $label (errors mean it was not loaded)"
as_root "$LAUNCHCTL" bootout "system/$label" || true

step "Remove $plist_target"
if [[ $dry_run -eq 1 || -e $plist_target || -L $plist_target ]]; then
    as_root "$RM" -f -- "$plist_target" || failed=1
else
    echo "Not present."
fi

step "Remove $helper_target"
if [[ $dry_run -eq 1 || -e $helper_target || -L $helper_target ]]; then
    as_root "$RM" -f -- "$helper_target" || failed=1
else
    echo "Not present."
fi

step "Remove the allowlist folder $support"
if [[ $keep_allowlist -eq 1 ]]; then
    echo "Kept (--keep-allowlist)."
elif [[ $dry_run -eq 1 || -e $support ]]; then
    as_root "$RM" -rf -- "$support" || failed=1
else
    echo "Not present."
fi

if [[ $failed -ne 0 ]]; then
    echo "error: some parts could not be removed; see the output above." >&2
    echo "hint: run the script again; it skips what is already gone." >&2
    exit 1
fi
step "Done"
