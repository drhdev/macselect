#!/bin/zsh
# Runs all CI steps locally: format lint, package build, stage-1 tests, Xcode build.
# Writes only to .build/ inside the project. Never sets MACSELECT_SYSTEM_TESTS.
set -euo pipefail

ROOT="${0:A:h:h}"
PACKAGE="$ROOT/Packages/MacselectKit"
BUILD="$ROOT/.build"

unset MACSELECT_SYSTEM_TESTS MACSELECT_TEST_LEDGER

mkdir -p "$BUILD"
touch "$BUILD/.metadata_never_index"

step() { print -P "%B==> $1%b" }

step "Formatierung prüfen (swift format lint)"
lint_paths=()
for dir in "$PACKAGE/Sources" "$PACKAGE/Tests" "$PACKAGE/Package.swift" "$ROOT/App" "$ROOT/CLI" "$ROOT/Helper"; do
    [[ -e "$dir" ]] && lint_paths+=("$dir")
done
xcrun swift-format lint --strict --recursive --configuration "$ROOT/.swift-format" "${lint_paths[@]}"

step "Paket bauen (swift build)"
swift build --package-path "$PACKAGE" --scratch-path "$BUILD/swiftpm"

step "Stufe-1-Tests (swift test)"
swift test --package-path "$PACKAGE" --scratch-path "$BUILD/swiftpm"

if [[ -d "$ROOT/macselect.xcodeproj" ]]; then
    for scheme in macselect macselect-cli macselect-helper; do
        step "Xcode-Build: $scheme"
        xcodebuild build \
            -project "$ROOT/macselect.xcodeproj" \
            -scheme "$scheme" \
            -configuration Debug \
            -destination 'platform=macOS,arch=arm64' \
            -derivedDataPath "$BUILD/xcode" \
            CODE_SIGNING_ALLOWED=NO \
            -quiet
    done
else
    step "Xcode-Projekt fehlt noch, Xcode-Build übersprungen"
fi

step "Alles grün"
