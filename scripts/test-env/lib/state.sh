# State capture for the test environment (plan §9). Sourced by snapshot.sh, cleanup.sh and verify-clean.sh.
# Every function here only reads system state, always through `ms_query`, so a dry run queries nothing.
# Requires scripts/lib/common.sh.

# MARK: - Locations

# Folder for snapshot, ledger, archive and cleanup report. Inside the project (.build/ is ignored by Git) and
# deliberately not named macselect-test-*, so the "temporary files" checkpoint never sees it.
MS_TEST_ENV_DIR="${MACSELECT_TEST_ENV_DIR:-$MS_BUILD_DIR/test-env}"
readonly MS_TEST_ENV_DIR
readonly MS_SNAPSHOT_DIR="$MS_TEST_ENV_DIR/snapshot"
readonly MS_LEDGER="$MS_TEST_ENV_DIR/system-tests.ledger"
readonly MS_LEDGER_ARCHIVE="$MS_TEST_ENV_DIR/archive"
readonly MS_CLEANUP_REPORT="$MS_TEST_ENV_DIR/cleanup-report.txt"

readonly MS_REAL_DATA_DIR="$HOME/Library/Application Support/macselect"
readonly MS_DEV_DATA_DIR="$HOME/Library/Application Support/macselect-dev"
readonly MS_DEV_HELPER_PLIST="/Library/LaunchDaemons/$MS_DEV_HELPER_ID.plist"
readonly MS_DEV_HELPER_SUPPORT="/Library/Application Support/macselect-dev"
readonly MS_DERIVED_DATA_ROOT="$HOME/Library/Developer/Xcode/DerivedData"
readonly MS_DEV_BUILD_APP="$MS_XCODE_DERIVED/Build/Products/Debug/$MS_APP_NAME"

# Traces a launched dev app leaves in ~/Library (checkpoint "App traces of the dev ID").
ms_dev_trace_paths() {
    printf '%s\n' \
        "$HOME/Library/Preferences/$MS_DEV_APP_ID.plist" \
        "$HOME/Library/Saved Application State/$MS_DEV_APP_ID.savedState" \
        "$HOME/Library/Caches/$MS_DEV_APP_ID" \
        "$HOME/Library/HTTPStorages/$MS_DEV_APP_ID" \
        "$HOME/Library/HTTPStorages/$MS_DEV_APP_ID.binarycookies" \
        "$HOME/Library/WebKit/$MS_DEV_APP_ID" \
        "$MS_DEV_DATA_DIR"
}

# MARK: - Mounted images

# One line per attached image: `image-path|whole-disk device|mount points (comma separated)`.
ms_capture_images() {
    ms_query "$MS_HDIUTIL" info | "$MS_AWK" -F '\t' '
        function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
        function flush() {
            if (image != "" || device != "") print image "|" device "|" mounts
            image = ""; device = ""; mounts = ""
        }
        /^=+$/ { flush(); next }
        /^image-path[ \t]*:/ { line = $0; sub(/^image-path[ \t]*:[ \t]*/, "", line); image = line; next }
        /^\/dev\/disk/ {
            dev = trim($1)
            if (device == "") { device = dev; sub(/s[0-9]+$/, "", device) }
            if (NF >= 3) { mp = trim($NF); if (mp ~ /^\//) mounts = (mounts == "" ? mp : mounts "," mp) }
        }
        END { flush() }
    ' | "$MS_SORT"
}

# True if an image line belongs to a test (image in a test folder or a macselect-test volume).
ms_is_test_image_line() {
    local line="$1" image mounts
    image="${line%%|*}"
    mounts="${line##*|}"
    ms_is_test_path "$image" && return 0
    case ",$mounts," in
        *,/Volumes/macselect-test*) return 0 ;;
    esac
    return 1
}

# MARK: - Network and other mounts

# The mount table, sorted.
ms_capture_mounts() {
    ms_query "$MS_MOUNT" | "$MS_SORT"
}

# Mount point of a line of `mount` output.
ms_mount_point_of() {
    printf '%s\n' "$1" | "$MS_AWK" '{
        if (match($0, / on \/.* \(/)) print substr($0, RSTART + 4, RLENGTH - 6)
    }'
}

# MARK: - Temporary files

# Every $TMPDIR/macselect-test-* entry (TMPDIR and the Darwin user temp dir).
ms_capture_temp() {
    local root
    while IFS= read -r root; do
        [[ -d $root ]] || continue
        ms_query "$MS_FIND" "$root" -mindepth 1 -maxdepth 1 -name 'macselect-test-*' || true
    done < <(ms_temp_roots)
}

# MARK: - Keychain

# macselect items of the login keychain, attributes only (never secrets):
# `class|service|account|security domain|server|path`, for every item whose service or security domain starts
# with local.macselect. `security dump-keychain` without -d never prints or asks for secret data.
ms_capture_keychain() {
    [[ -e $MS_LOGIN_KEYCHAIN ]] || return 0
    ms_query "$MS_SECURITY" dump-keychain "$MS_LOGIN_KEYCHAIN" 2>/dev/null | "$MS_AWK" '
        function flush() {
            if (cls != "" && (index(svce, "local.macselect") == 1 || index(sdmn, "local.macselect") == 1))
                print cls "|" svce "|" acct "|" sdmn "|" srvr "|" path
            cls = ""; svce = ""; acct = ""; sdmn = ""; srvr = ""; path = ""
        }
        /^keychain: / { flush(); next }
        /^class: / { value = $0; sub(/^class: /, "", value); gsub(/"/, "", value); cls = value; next }
        /^[ \t]*"(svce|acct|sdmn|srvr|path)"<blob>="/ {
            line = $0; sub(/^[ \t]*/, "", line)
            name = substr(line, 2, 4)
            value = line; sub(/^"[a-z]+"<blob>="/, "", value); sub(/"$/, "", value)
            if (name == "svce") svce = value
            else if (name == "acct") acct = value
            else if (name == "sdmn") sdmn = value
            else if (name == "srvr") srvr = value
            else if (name == "path") path = value
        }
        END { flush() }
    ' | "$MS_SORT" -u
}

# Filters keychain lines by scope: test (prefix local.macselect.test.), dev (prefix local.macselect.dev) or
# release (exactly the release service or security domain).
ms_filter_keychain() {
    local scope="$1" line service domain
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        IFS='|' read -r _ service _ domain _ _ <<<"$line"
        case "$scope" in
            test)
                [[ $service == "$MS_KEYCHAIN_TEST_PREFIX"* || $domain == "$MS_KEYCHAIN_TEST_PREFIX"* ]] && printf '%s\n' "$line"
                ;;
            dev)
                [[ $service == "$MS_KEYCHAIN_DEV_PREFIX".* || $domain == "$MS_KEYCHAIN_DEV_PREFIX" ]] && printf '%s\n' "$line"
                ;;
            release)
                [[ $service == "$MS_KEYCHAIN_RELEASE_PREFIX.image-password" || $domain == "$MS_KEYCHAIN_RELEASE_PREFIX" ]] && printf '%s\n' "$line"
                ;;
        esac
    done
    return 0
}

# MARK: - launchd

# launchd job names in the GUI session that mention local.macselect.
ms_capture_launchd_gui() {
    local uid
    uid="$("$MS_ID" -u)"
    ms_query "$MS_LAUNCHCTL" print "gui/$uid" 2>/dev/null |
        "$MS_GREP" -o -E '[A-Za-z0-9._-]*local\.macselect\.[A-Za-z0-9._-]*' | "$MS_SORT" -u || true
}

# `present` or `absent` for the system daemons of the dev and release helper.
ms_capture_launchd_system() {
    local label
    for label in "$MS_DEV_HELPER_ID" "$MS_RELEASE_HELPER_ID"; do
        if [[ $MS_DRY_RUN -eq 1 ]]; then
            ms_query "$MS_LAUNCHCTL" print "system/$label"
        elif "$MS_LAUNCHCTL" print "system/$label" >/dev/null 2>&1; then
            printf '%s|present\n' "$label"
        else
            printf '%s|absent\n' "$label"
        fi
    done
}

# MARK: - Files

# Existing dev traces, the dev helper plist, Xcode DerivedData folders and the installed app (one path per line).
ms_capture_files() {
    local path
    while IFS= read -r path; do
        [[ -e $path ]] && printf 'dev-trace|%s\n' "$path"
    done < <(ms_dev_trace_paths)
    [[ -e $MS_DEV_HELPER_PLIST ]] && printf 'dev-helper|%s\n' "$MS_DEV_HELPER_PLIST"
    [[ -e $MS_DEV_HELPER_SUPPORT ]] && printf 'dev-helper|%s\n' "$MS_DEV_HELPER_SUPPORT"
    if [[ -d $MS_DERIVED_DATA_ROOT ]]; then
        ms_query "$MS_FIND" "$MS_DERIVED_DATA_ROOT" -mindepth 1 -maxdepth 1 -name 'macselect-*' 2>/dev/null |
            "$MS_AWK" '{ print "derived-data|" $0 }' || true
    fi
    [[ -e $MS_INSTALLED_APP ]] && printf 'release|%s\n' "$MS_INSTALLED_APP"
    [[ -e "/Library/LaunchDaemons/$MS_RELEASE_HELPER_ID.plist" ]] &&
        printf 'release|%s\n' "/Library/LaunchDaemons/$MS_RELEASE_HELPER_ID.plist"
    return 0
}

# MARK: - Launch Services

# Paths Launch Services knows for the dev app ID.
ms_capture_launch_services() {
    ms_query "$MS_LSREGISTER" -dump 2>/dev/null | "$MS_AWK" -v target="$MS_DEV_APP_ID" '
        function clean(s) { sub(/^[a-zA-Z]+:[ \t]+/, "", s); sub(/[ \t]+\(0x[0-9a-fA-F]+\)$/, "", s); return s }
        /^-+$/ { if (id == target && p != "") print p; id = ""; p = ""; next }
        /^path:/ { p = clean($0); next }
        /^identifier:/ { id = clean($0); next }
        END { if (id == target && p != "") print p }
    ' | "$MS_SORT" -u || true
}

# MARK: - Real data

# Listing of the real data folder: size, modification time and path per entry. Reads metadata only, never
# file contents, and never changes anything there.
ms_capture_real_data() {
    if [[ ! -d $MS_REAL_DATA_DIR ]]; then
        printf 'absent\n'
        return 0
    fi
    ms_query "$MS_FIND" "$MS_REAL_DATA_DIR" -exec "$MS_STAT" -f '%z %m %N' {} + 2>/dev/null | "$MS_SORT" || true
}

# MARK: - All checkpoints

readonly MS_STATE_FILES="images mounts temp keychain launchd-gui launchd-system files launch-services real-data"

# Writes one file per checkpoint into a folder.
ms_capture_all() {
    local dir="$1"
    "$MS_MKDIR" -p "$dir"
    ms_capture_images >"$dir/images.txt"
    ms_capture_mounts >"$dir/mounts.txt"
    ms_capture_temp >"$dir/temp.txt"
    ms_capture_keychain >"$dir/keychain.txt"
    ms_capture_launchd_gui >"$dir/launchd-gui.txt"
    ms_capture_launchd_system >"$dir/launchd-system.txt"
    ms_capture_files >"$dir/files.txt"
    ms_capture_launch_services >"$dir/launch-services.txt"
    ms_capture_real_data >"$dir/real-data.txt"
    "$MS_DATE" +%s >"$dir/created-at.txt"
}

# MARK: - Ledger

# Appends one JSON Lines entry (kind, identifier, path) to the ledger, before the thing is created.
ms_ledger_record() {
    local ledger="$1" kind="$2" identifier="$3" path="$4" line
    line="$("$MS_JQ" -n -c --arg kind "$kind" --arg identifier "$identifier" --arg path "$path" \
        '{kind: $kind, identifier: $identifier, path: $path}')"
    if [[ $MS_DRY_RUN -eq 1 ]]; then
        printf 'DRY-RUN: append to %s: %s\n' "$ledger" "$line"
        return 0
    fi
    printf '%s\n' "$line" >>"$ledger"
}

# Ledger entries in reverse order as `kind<US>identifier<US>path` (US = 0x1f). Lines that are not valid JSON
# (e.g. a crash in the middle of a write) are skipped; ms_ledger_invalid_count reports them.
ms_ledger_entries_reversed() {
    local ledger="$1"
    [[ -s $ledger ]] || return 0
    "$MS_TAIL" -r "$ledger" | "$MS_JQ" -R -r \
        'fromjson? | [(.kind // "" | tostring), (.identifier // "" | tostring), (.path // "" | tostring)] | join("\u001f")'
}

ms_ledger_invalid_count() {
    local ledger="$1" total valid
    [[ -s $ledger ]] || {
        printf '0\n'
        return 0
    }
    total="$("$MS_GREP" -c -v -E '^[[:space:]]*$' "$ledger" || true)"
    valid="$("$MS_JQ" -R -r 'fromjson? | "x"' "$ledger" | "$MS_GREP" -c . || true)"
    printf '%s\n' $((total - valid))
}
