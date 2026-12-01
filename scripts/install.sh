#!/bin/bash
# Installs the signed Release build to /Applications, optionally with the root helper.
# Phase I only, at the user's explicit request (CLAUDE.md §8); during Waves 0–3 only with --dry-run.
set -euo pipefail

# shellcheck source=lib/common.sh
source "$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/install.sh [--helper] [--dry-run] [--help]

Copies .build/xcode/Build/Products/Release/macselect.app (built and signed by
scripts/build.sh) to /Applications/macselect.app. An existing installation is replaced;
running the script again gives the same result (idempotent).

Options:
  --helper    Also install the root helper via scripts/helper-install.sh
              (asks for your admin password through sudo).
  --dry-run   Print every command instead of running it. Queries no system state.
  --help      Show this help.

Login item: macselect registers itself as a login item through SMAppService. Turn it on
in macselect > Settings > General > Open at Login after the first launch.
Full Disk Access: grant it yourself in System Settings > Privacy & Security.
EOF
}

ms_parse_common_flags "$@"
install_helper=0
for arg in ${MS_ARGS[@]+"${MS_ARGS[@]}"}; do
    case "$arg" in
        --helper) install_helper=1 ;;
        *) ms_die "Unknown argument: $arg" "Run scripts/install.sh --help for the options." ;;
    esac
done

readonly BUILT_APP="$MS_XCODE_DERIVED/Build/Products/Release/$MS_APP_NAME"
readonly STAGING="/Applications/.macselect.app.installing"
readonly PREVIOUS="/Applications/.macselect.app.previous"

ms_require_tool "$MS_CODESIGN" "$MS_DITTO" "$MS_PLUTIL" "$MS_PGREP"

# MARK: - Checks

ms_step "Check the Release build"
if [[ ! -d $BUILT_APP ]]; then
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        ms_info "Dry run: $BUILT_APP does not exist yet (scripts/build.sh creates it)."
    else
        ms_die "No Release build at $BUILT_APP." "Run scripts/build.sh first."
    fi
else
    bundle_id="$("$MS_PLUTIL" -extract CFBundleIdentifier raw -o - "$BUILT_APP/Contents/Info.plist")"
    [[ $bundle_id == "$MS_RELEASE_APP_ID" ]] ||
        ms_die "The build has bundle ID \"$bundle_id\", not $MS_RELEASE_APP_ID." "Dev builds are never installed; run scripts/build.sh."
fi

ms_step "Check the signature"
if [[ $MS_DRY_RUN -eq 1 ]]; then
    ms_run "$MS_CODESIGN" --verify --strict --deep "$BUILT_APP"
else
    "$MS_CODESIGN" --verify --strict --deep "$BUILT_APP" ||
        ms_die "The build's signature is invalid." "Run scripts/build.sh again."
    authority="$("$MS_CODESIGN" -dvv "$BUILT_APP" 2>&1 | "$MS_GREP" -F 'Authority=' | "$MS_HEAD" -n 1 || true)"
    [[ $authority == "Authority=$MS_SIGNING_IDENTITY" ]] ||
        ms_die "The build is not signed with \"$MS_SIGNING_IDENTITY\" (${authority:-ad-hoc})." "Run scripts/build.sh, which signs with the local certificate."
fi

ms_step "Check that macselect is not running"
running="$(ms_query "$MS_PGREP" -f "$MS_INSTALLED_APP/Contents/MacOS/" || true)"
if [[ -n $running ]]; then
    ms_die "macselect is running." "Quit it from the menu bar (macselect > Quit) and run this script again."
fi

# MARK: - Copy

ms_step "Install to $MS_INSTALLED_APP"
ms_run "$MS_RM" -rf -- "$STAGING" "$PREVIOUS"
ms_run "$MS_DITTO" "$BUILT_APP" "$STAGING"
if [[ -e $MS_INSTALLED_APP ]]; then
    ms_run "$MS_MV" -- "$MS_INSTALLED_APP" "$PREVIOUS"
fi
ms_run "$MS_MV" -- "$STAGING" "$MS_INSTALLED_APP"
ms_run "$MS_RM" -rf -- "$PREVIOUS"

ms_step "Register with Launch Services"
ms_run "$MS_LSREGISTER" -f "$MS_INSTALLED_APP"

# MARK: - Helper

if [[ $install_helper -eq 1 ]]; then
    ms_step "Install the root helper"
    helper_install="$MS_SCRIPTS_DIR/helper-install.sh"
    [[ -x $helper_install ]] || ms_die "$helper_install is missing." "It belongs to work package C3; install the helper later from macselect > Settings."
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        "$helper_install" --dry-run
    else
        "$helper_install"
    fi
fi

ms_step "Installed"
ms_info "Open macselect from /Applications. Turn on Open at Login in its settings if wanted."
ms_info "Grant Full Disk Access yourself: System Settings > Privacy & Security > Full Disk Access."
ms_info "scripts/uninstall.sh removes everything again."
