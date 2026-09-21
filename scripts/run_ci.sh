#!/bin/sh

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$project_root"

printf '==> [1/4] Validating shell scripts syntax...\n'
/bin/sh -n \
    "$project_root/scripts/install_local.sh" \
    "$project_root/scripts/verify_project_structure.sh" \
    "$project_root/scripts/run_ci.sh"
printf 'Shell syntax OK.\n\n'

printf '==> [2/4] Validating project structure and rules...\n'
"$project_root/scripts/verify_project_structure.sh"
printf '\n'

printf '==> [3/4] Running unit tests with Code Coverage enabled...\n'
killall Sleep 2>/dev/null || true
derived_data_path=$(mktemp -d /tmp/Sleep-ci-derived-data.XXXXXX)

cleanup() {
    [ ! -e "$derived_data_path" ] || rm -rf "$derived_data_path"
}

trap cleanup EXIT HUP INT TERM

xcodebuild test \
    -project "$project_root/Sleep.xcodeproj" \
    -scheme Sleep \
    -destination 'platform=macOS' \
    -derivedDataPath "$derived_data_path" \
    -enableCodeCoverage YES

printf '\n==> Code Coverage Report:\n'
latest_result=$(find "$derived_data_path/Logs/Test" -name "*.xcresult" | sort | tail -n 1)
if [ -n "$latest_result" ] && command -v xcrun >/dev/null 2>&1; then
    xcrun xccov view --report "$latest_result" | head -n 40 || true
fi
printf '\n'

printf '==> [4/4] Building Release configuration...\n'
xcodebuild build \
    -project "$project_root/Sleep.xcodeproj" \
    -scheme Sleep \
    -configuration Release \
    -derivedDataPath "$derived_data_path"

printf '\nAll CI checks passed successfully! Project is in pristine condition.\n'
