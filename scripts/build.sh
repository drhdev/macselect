#!/bin/bash
# Builds the Release app and signs it with the local certificate "macselect Local Signing".
# Writes only to .build/ inside the project. Phase I only (CLAUDE.md §8); during Waves 0–3 only with --dry-run.
set -euo pipefail

# shellcheck source=lib/common.sh
source "$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/build.sh [--dry-run] [--help]

Builds the Release configuration of macselect (app with embedded CLI and root helper) into
.build/xcode and signs it inside-out with the local code signing certificate
"macselect Local Signing" (Hardened Runtime, no entitlements, no network timestamp).

Aborts with a clear message if the certificate is missing; create it with
scripts/create-signing-cert.sh.

Options:
  --dry-run   Print every command instead of running it. Queries no keychain.
  --help      Show this help.

Result: .build/xcode/Build/Products/Release/macselect.app
EOF
}

ms_parse_common_flags "$@"
if [[ ${#MS_ARGS[@]} -gt 0 ]]; then
    ms_die "Unknown argument: ${MS_ARGS[0]}" "Run scripts/build.sh --help for the options."
fi

readonly APP="$MS_XCODE_DERIVED/Build/Products/Release/$MS_APP_NAME"
readonly CLI_BINARY="$APP/Contents/Helpers/macselect"
readonly HELPER_BINARY="$APP/Contents/Library/LaunchDaemons/macselect-helper"

ms_require_tool "$MS_XCODEBUILD" "$MS_CODESIGN" "$MS_SECURITY" "$MS_PLUTIL" "$MS_FIND"

# MARK: - Certificate

ms_step "Check signing certificate \"$MS_SIGNING_IDENTITY\""
identities="$(ms_query "$MS_SECURITY" find-identity -p codesigning "$MS_LOGIN_KEYCHAIN" || true)"
if [[ $MS_DRY_RUN -eq 1 ]]; then
    ms_info "Dry run: certificate not checked."
elif ! printf '%s\n' "$identities" | "$MS_GREP" -F -q "\"$MS_SIGNING_IDENTITY\""; then
    ms_die "The code signing certificate \"$MS_SIGNING_IDENTITY\" is missing from the login keychain." \
        "Create it once with scripts/create-signing-cert.sh (or Keychain Access > Certificate Assistant, type Code Signing), then run this script again."
else
    ms_info "Found."
fi

# MARK: - Build

ms_step "Build Release (xcodebuild, unsigned)"
ms_run "$MS_XCODEBUILD" build \
    -project "$MS_PROJECT" \
    -scheme macselect \
    -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$MS_XCODE_DERIVED" \
    CODE_SIGNING_ALLOWED=NO \
    -quiet

if [[ $MS_DRY_RUN -eq 0 ]]; then
    [[ -d $APP ]] || ms_die "The build did not produce $APP." "Check the xcodebuild output above."
    bundle_id="$("$MS_PLUTIL" -extract CFBundleIdentifier raw -o - "$APP/Contents/Info.plist")"
    [[ $bundle_id == "$MS_RELEASE_APP_ID" ]] ||
        ms_die "Unexpected bundle ID \"$bundle_id\" (expected $MS_RELEASE_APP_ID)." "Check the Release build settings of the macselect target."
    [[ -f $CLI_BINARY ]] || ms_die "The CLI is missing at $CLI_BINARY." "Check the embed phase of the macselect target."
    [[ -f $HELPER_BINARY ]] || ms_die "The helper is missing at $HELPER_BINARY." "Check the embed phase of the macselect target."
fi

# MARK: - Sign (inside-out)

sign() {
    ms_run "$MS_CODESIGN" --force --sign "$MS_SIGNING_IDENTITY" --options runtime --timestamp=none "$@"
}

ms_step "Sign nested code"
if [[ $MS_DRY_RUN -eq 0 && -d "$APP/Contents/Frameworks" ]]; then
    while IFS= read -r -d '' nested; do
        sign "$nested"
    done < <("$MS_FIND" "$APP/Contents/Frameworks" -depth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0)
fi
sign --identifier "$MS_RELEASE_CLI_ID" "$CLI_BINARY"
sign --identifier "$MS_RELEASE_HELPER_ID" "$HELPER_BINARY"

ms_step "Sign app"
sign "$APP"

ms_step "Verify signature"
ms_run "$MS_CODESIGN" --verify --strict --deep --verbose=2 "$APP"

ms_step "Done: $APP"
ms_info "Install it with scripts/install.sh."
