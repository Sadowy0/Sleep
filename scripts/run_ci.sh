#!/bin/sh

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
if [ "${DOPPLER_ON_HOST:-0}" != "1" ] && [ "${DOPPEL_MANAGED_APPLICATION:-0}" = "1" ] && [ -f "/Users/Mike/Documents/Projects/0. Personal/0.Doppler/engine/build-queue.py" ]; then
    exec /usr/bin/python3 -B "/Users/Mike/Documents/Projects/0. Personal/0.Doppler/engine/build-queue.py" --label "sleep-ci" -- "$0" "$@"
fi
host_cpus=$(/usr/bin/python3 -B -c 'import os; print(os.cpu_count() or 8)' 2>/dev/null || printf '8')
build_jobs=$host_cpus
if [ "$host_cpus" -ge 8 ]; then build_jobs=$((host_cpus - 1)); fi
[ "$build_jobs" -ge 4 ] || build_jobs=4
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
derived_data_path=${SLEEP_DERIVED_DATA_PATH:-$HOME/Library/Caches/Sleep/DerivedData}
mkdir -p "$derived_data_path"

# Sleep sets LSMultipleInstancesProhibited=true, so hosted tests must run in
# a single runner process instead of spawning parallel clones of Sleep.app.
xcodebuild test \
    -project "$project_root/Sleep.xcodeproj" \
    -scheme Sleep \
    -destination 'platform=macOS' \
    -derivedDataPath "$derived_data_path" \
    -jobs "$build_jobs" \
    -parallel-testing-enabled NO \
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
    -jobs "$build_jobs" \
    -derivedDataPath "$derived_data_path"

printf '\nAll CI checks passed successfully! Project is in pristine condition.\n'
