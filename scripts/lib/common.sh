# Shared helpers for the macselect scripts. Sourced, never executed.
# Compatible with /bin/bash 3.2 (no associative arrays, guarded empty arrays under `set -u`).
#
# Every system-changing command goes through `run`; every read-only system query goes through `query`.
# With --dry-run, `run` prints the command instead of executing it and `query` prints what it would ask and
# returns no output, so a dry run neither changes nor reads system state (no keychain, launchd or hdiutil access).

# MARK: - Absolute tool paths (never rely on PATH)

readonly MS_HDIUTIL=/usr/bin/hdiutil
readonly MS_SECURITY=/usr/bin/security
readonly MS_LAUNCHCTL=/bin/launchctl
readonly MS_TCCUTIL=/usr/bin/tccutil
readonly MS_DISKUTIL=/usr/sbin/diskutil
readonly MS_MOUNT=/sbin/mount
readonly MS_UMOUNT=/sbin/umount
readonly MS_CODESIGN=/usr/bin/codesign
readonly MS_XCODEBUILD=/usr/bin/xcodebuild
readonly MS_XCRUN=/usr/bin/xcrun
readonly MS_OPENSSL=/usr/bin/openssl
readonly MS_DITTO=/usr/bin/ditto
readonly MS_DEFAULTS=/usr/bin/defaults
readonly MS_PGREP=/usr/bin/pgrep
readonly MS_PLUTIL=/usr/bin/plutil
readonly MS_JQ=/usr/bin/jq
readonly MS_SUDO=/usr/bin/sudo
readonly MS_ID=/usr/bin/id
readonly MS_FIND=/usr/bin/find
readonly MS_STAT=/usr/bin/stat
readonly MS_SHASUM=/usr/bin/shasum
readonly MS_UUIDGEN=/usr/bin/uuidgen
readonly MS_GETCONF=/usr/bin/getconf
readonly MS_MKTEMP=/usr/bin/mktemp
readonly MS_TAIL=/usr/bin/tail
readonly MS_HEAD=/usr/bin/head
readonly MS_TEE=/usr/bin/tee
readonly MS_BASENAME=/usr/bin/basename
readonly MS_AWK=/usr/bin/awk
readonly MS_GREP=/usr/bin/grep
readonly MS_SORT=/usr/bin/sort
readonly MS_DIFF=/usr/bin/diff
readonly MS_DATE=/bin/date
readonly MS_RM=/bin/rm
readonly MS_MV=/bin/mv
readonly MS_MKDIR=/bin/mkdir
readonly MS_CHMOD=/bin/chmod
readonly MS_LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# MARK: - Project constants

MS_SCRIPTS_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
MS_ROOT="$(cd "$MS_SCRIPTS_DIR/.." && pwd -P)"
readonly MS_SCRIPTS_DIR MS_ROOT
readonly MS_BUILD_DIR="$MS_ROOT/.build"
readonly MS_XCODE_DERIVED="$MS_BUILD_DIR/xcode"
readonly MS_SWIFTPM_SCRATCH="$MS_BUILD_DIR/swiftpm"
readonly MS_PACKAGE_DIR="$MS_ROOT/Packages/MacselectKit"
readonly MS_PROJECT="$MS_ROOT/macselect.xcodeproj"

readonly MS_SIGNING_IDENTITY="macselect Local Signing"

readonly MS_RELEASE_APP_ID="local.macselect.app"
readonly MS_RELEASE_CLI_ID="local.macselect.cli"
readonly MS_RELEASE_HELPER_ID="local.macselect.helper"
readonly MS_DEV_APP_ID="local.macselect.app.dev"
readonly MS_DEV_CLI_ID="local.macselect.cli.dev"
readonly MS_DEV_HELPER_ID="local.macselect.helper.dev"

# Keychain prefixes (decision E18).
readonly MS_KEYCHAIN_RELEASE_PREFIX="local.macselect"
readonly MS_KEYCHAIN_DEV_PREFIX="local.macselect.dev"
readonly MS_KEYCHAIN_TEST_PREFIX="local.macselect.test."

readonly MS_APP_NAME="macselect.app"
readonly MS_INSTALLED_APP="/Applications/$MS_APP_NAME"
readonly MS_LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

# MARK: - State

MS_DRY_RUN=0
MS_ASSUME_YES=0

# MARK: - Output

ms_step() { printf '==> %s\n' "$*"; }
ms_info() { printf '    %s\n' "$*"; }
ms_warn() { printf 'warning: %s\n' "$*" >&2; }
ms_error() { printf 'error: %s\n' "$*" >&2; }

# Prints an error with a hint on what to do and exits.
ms_die() {
    ms_error "$1"
    if [[ $# -gt 1 ]]; then
        printf '       %s\n' "$2" >&2
    fi
    exit 1
}

# Quotes a command so it can be copied into a shell.
ms_quote() {
    local out="" arg
    for arg in "$@"; do
        out+="$(printf '%q' "$arg") "
    done
    printf '%s' "${out% }"
}

# MARK: - Command wrappers

# Dry-run messages go to file descriptor 3, a copy of the original stdout, so they stay visible even when a
# command's output is captured or redirected.
exec 3>&1

# Runs a system-changing command, or prints it with --dry-run.
ms_run() {
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: %s\n' "$(ms_quote "$@")" >&3
        return 0
    fi
    "$@"
}

# Runs a read-only system query. With --dry-run it only announces the query and outputs nothing.
ms_query() {
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN (query, not run): %s\n' "$(ms_quote "$@")" >&3
        return 0
    fi
    "$@"
}

# Asks a yes/no question. Default is no. --yes answers yes; a dry run or a non-interactive shell answers no.
ms_confirm() {
    local question="$1" answer=""
    if [[ $MS_ASSUME_YES -eq 1 ]]; then
        return 0
    fi
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: would ask "%s" (answered no in a dry run)\n' "$question"
        return 1
    fi
    if [[ ! -t 0 ]]; then
        ms_warn "Not asking \"$question\" without a terminal; answering no."
        return 1
    fi
    read -r -p "$question [y/N] " answer
    [[ $answer == "y" || $answer == "Y" || $answer == "yes" ]]
}

# MARK: - Guards

ms_require_tool() {
    local tool
    for tool in "$@"; do
        [[ -x $tool ]] || ms_die "Required tool $tool is missing." "It ships with macOS or Xcode; install Xcode 27 and select it with xcode-select."
    done
}

# Refuses to continue for anything that is not a dev or test identifier (test scripts never touch release items).
ms_require_test_identifier() {
    local identifier="$1"
    case "$identifier" in
        "$MS_KEYCHAIN_TEST_PREFIX"*) return 0 ;;
        local.macselect.*.dev | local.macselect.dev) return 0 ;;
        local.macselect.dev.*) return 0 ;;
    esac
    ms_die "Refusing to touch \"$identifier\": test scripts only work on dev or test identifiers." \
        "Release items (local.macselect.app, local.macselect.helper, prefix local.macselect) are never touched by tests."
}

# True if a path is a macselect test location (a macselect-test-* item or inside a macselect-test folder).
ms_is_test_path() {
    local path="$1"
    [[ $path == /* ]] || return 1
    case "$path" in
        *"/../"* | *"/./"* | *"/.." | *"/.") return 1 ;;
        */macselect-test-* | */macselect-test/* | */macselect-test) return 0 ;;
    esac
    return 1
}

# The user's temporary folders (TMPDIR and the Darwin per-user temp dir), deduplicated, without trailing slash.
ms_temp_roots() {
    local first="${TMPDIR:-}" second=""
    second="$("$MS_GETCONF" DARWIN_USER_TEMP_DIR 2>/dev/null || true)"
    first="${first%/}"
    second="${second%/}"
    [[ -n $first ]] && printf '%s\n' "$first"
    if [[ -n $second && $second != "$first" ]]; then
        printf '%s\n' "$second"
    fi
    return 0
}

# Parses the common flags --dry-run, --yes and --help. Calls `usage` (defined by the script) for --help.
# Unknown arguments are left in MS_ARGS for the script.
MS_ARGS=()
ms_parse_common_flags() {
    MS_ARGS=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --dry-run) MS_DRY_RUN=1 ;;
            --yes | -y) MS_ASSUME_YES=1 ;;
            --help | -h)
                usage
                exit 0
                ;;
            *) MS_ARGS+=("$1") ;;
        esac
        shift
    done
}
