#!/bin/bash
# Creates the local code signing certificate "macselect Local Signing" in the login keychain.
# Deliberately permanent (concept 7.1.1): a stable identity keeps Full Disk Access and keychain grants across updates.
# Phase I only (CLAUDE.md §8); during Waves 0–3 only with --dry-run.
set -euo pipefail

# shellcheck source=lib/common.sh
source "$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/create-signing-cert.sh [--trust] [--dry-run] [--help]

Creates a self-signed code signing certificate "macselect Local Signing" (RSA 3072,
valid 10 years, extended key usage Code Signing) and imports key and certificate into
the login keychain. Only /usr/bin/codesign may use the private key without asking.

Does nothing if the certificate already exists (idempotent).

The key is generated in a private temporary folder (mode 0700), imported, and the
folder is deleted right away, also on errors. No password is used or stored.

Options:
  --trust     Also mark the certificate as trusted for code signing in your user
              trust settings. macOS asks for your password in its own dialog.
  --dry-run   Print every command instead of running it. Queries no keychain.
  --help      Show this help.

Back the certificate up afterwards (Keychain Access > My Certificates > Export),
because a new certificate resets Full Disk Access and keychain access grants.
EOF
}

ms_parse_common_flags "$@"
trust=0
for arg in ${MS_ARGS[@]+"${MS_ARGS[@]}"}; do
    case "$arg" in
        --trust) trust=1 ;;
        *) ms_die "Unknown argument: $arg" "Run scripts/create-signing-cert.sh --help for the options." ;;
    esac
done

ms_require_tool "$MS_OPENSSL" "$MS_SECURITY" "$MS_MKTEMP"

# MARK: - Already there?

ms_step "Check for an existing certificate \"$MS_SIGNING_IDENTITY\""
identities="$(ms_query "$MS_SECURITY" find-identity -p codesigning "$MS_LOGIN_KEYCHAIN" || true)"
if [[ $MS_DRY_RUN -eq 0 ]] && printf '%s\n' "$identities" | "$MS_GREP" -F -q "\"$MS_SIGNING_IDENTITY\""; then
    ms_info "Already present in the login keychain. Nothing to do."
    exit 0
fi

# MARK: - Generate

if [[ $MS_DRY_RUN -eq 1 ]]; then
    work="\$TMPDIR/macselect-cert.XXXXXX"
    ms_info "Dry run: a private temporary folder would be created at $work and deleted afterwards."
else
    umask 077
    work="$("$MS_MKTEMP" -d "${TMPDIR:-/tmp}/macselect-cert.XXXXXX")"
    trap '"$MS_RM" -rf -- "$work"' EXIT
fi

config="$work/openssl.cnf"
key="$work/key.pem"
cert="$work/cert.pem"

if [[ $MS_DRY_RUN -eq 0 ]]; then
    cat >"$config" <<EOF
[ req ]
distinguished_name = dn
prompt = no
x509_extensions = ext

[ dn ]
CN = $MS_SIGNING_IDENTITY

[ ext ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF
else
    ms_info "Dry run: would write the OpenSSL configuration (CN, Code Signing extended key usage) to $config."
fi

ms_step "Generate key and self-signed certificate"
ms_run "$MS_OPENSSL" req -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 \
    -config "$config" -keyout "$key" -out "$cert"

# MARK: - Import

ms_step "Import into the login keychain"
ms_run "$MS_SECURITY" import "$key" -k "$MS_LOGIN_KEYCHAIN" -t priv -f openssl -T "$MS_CODESIGN"
ms_run "$MS_SECURITY" import "$cert" -k "$MS_LOGIN_KEYCHAIN" -t cert

if [[ $trust -eq 1 ]]; then
    ms_step "Trust the certificate for code signing (macOS asks for your password)"
    ms_run "$MS_SECURITY" add-trusted-cert -p codeSign -k "$MS_LOGIN_KEYCHAIN" "$cert"
fi

# MARK: - Check

ms_step "Check the new identity"
if [[ $MS_DRY_RUN -eq 0 ]]; then
    if "$MS_SECURITY" find-identity -p codesigning "$MS_LOGIN_KEYCHAIN" | "$MS_GREP" -F -q "\"$MS_SIGNING_IDENTITY\""; then
        ms_info "\"$MS_SIGNING_IDENTITY\" is ready. Build with scripts/build.sh."
    else
        ms_die "The certificate was imported but no signing identity \"$MS_SIGNING_IDENTITY\" shows up." \
            "Open Keychain Access, check My Certificates, and remove partial entries before trying again."
    fi
else
    ms_run "$MS_SECURITY" find-identity -p codesigning "$MS_LOGIN_KEYCHAIN"
fi
ms_info "Back the certificate up now: Keychain Access > My Certificates > \"$MS_SIGNING_IDENTITY\" > Export."
