#!/bin/zsh
# Removes build products inside the project (.build/) and nothing else.
set -euo pipefail

ROOT="${0:A:h:h}"
if [[ "${1:-}" == "--dry-run" ]]; then
    print "Würde löschen: $ROOT/.build"
    exit 0
fi
rm -rf -- "$ROOT/.build"
print "Gelöscht: $ROOT/.build"
