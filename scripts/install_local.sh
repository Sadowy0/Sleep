#!/bin/sh

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
if [ "${DOPPLER_ON_HOST:-0}" != "1" ] && [ "${DOPPEL_MANAGED_APPLICATION:-0}" = "1" ] && [ -f "/Users/Mike/Documents/Projects/0. Personal/0.Doppler/engine/build-queue.py" ]; then
    exec /usr/bin/python3 -B "/Users/Mike/Documents/Projects/0. Personal/0.Doppler/engine/build-queue.py" --label "sleep-install" -- "$0" "$@"
fi
derived_data=${SLEEP_DERIVED_DATA_PATH:-$HOME/Library/Caches/Sleep/DerivedData}
host_cpus=$(/usr/bin/python3 -B -c 'import os; print(os.cpu_count() or 8)' 2>/dev/null || printf '8')
build_jobs=$host_cpus
if [ "$host_cpus" -ge 8 ]; then build_jobs=$((host_cpus - 1)); fi
[ "$build_jobs" -ge 4 ] || build_jobs=4
installed_application=/Applications/Sleep.app
trash_helper=$(command -v agent-trash || true)
[ -n "$trash_helper" ] || trash_helper="$HOME/.local/share/doppler/agent-bin/agent-trash"
[ -n "$trash_helper" ] && [ -x "$trash_helper" ] || {
    printf '%s\n' 'error: Sleep install: System Trash helper is required' >&2
    exit 1
}
staging_directory=$(mktemp -d /tmp/Sleep-install-staging.XXXXXX)
mkdir -p "$derived_data"

fail() {
    printf '%s\n' "error: Sleep install: $1" >&2
    exit 1
}

case "$staging_directory" in
    /tmp/Sleep-install-staging.*) ;;
    *) fail 'invalid staging directory' ;;
esac

cleanup() {
    [ ! -e "$staging_directory" ] || "$trash_helper" "$staging_directory"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

/bin/sh "$project_root/scripts/verify_project_structure.sh"

sign_identity=${SLEEP_CODE_SIGN_IDENTITY:-}
if [ -z "$sign_identity" ]; then
    sign_identity=$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null |
        /usr/bin/awk '/"Apple Development:/ { print $2 }' | LC_ALL=C sort | head -n 1 || true)
fi
[ -n "$sign_identity" ] || sign_identity=-

build_release() {
    /usr/bin/xcodebuild \
        -project "$project_root/Sleep.xcodeproj" \
        -scheme Sleep \
        -configuration Release \
        -jobs "$build_jobs" \
        "$@" \
        CODE_SIGN_STYLE=Manual \
        CODE_SIGN_IDENTITY="$sign_identity" \
        build
}

build_release -derivedDataPath "$derived_data"
application_path="$derived_data/Build/Products/Release/Sleep.app"
[ -d "$application_path" ] || fail 'missing local Release app'
[ ! -L "$installed_application" ] || fail 'installation destination must not be a symbolic link'
[ ! -e "$installed_application" ] || [ -d "$installed_application" ] ||
    fail 'installation destination exists but is not an app bundle'

staged_application="$staging_directory/Sleep.app"
backup_application="$staging_directory/Previous Sleep.app"
/usr/bin/ditto "$application_path" "$staged_application"
/usr/bin/codesign --force --deep --sign "$sign_identity" "$staged_application"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$staged_application"

running_pids=$(/usr/bin/pgrep -f '^/Applications/Sleep\.app/Contents/MacOS/Sleep$' || true)
[ -z "$running_pids" ] || /bin/kill $running_pids

if [ -d "$installed_application" ]
then
    /bin/mv "$installed_application" "$backup_application"
fi

if ! /bin/mv "$staged_application" "$installed_application" ||
    ! /usr/bin/codesign --verify --deep --strict --verbose=2 "$installed_application"
then
    [ ! -d "$installed_application" ] ||
        /bin/mv "$installed_application" "$staging_directory/Failed Sleep.app"
    [ ! -d "$backup_application" ] || /bin/mv "$backup_application" "$installed_application"
    fail 'installation failed; the previous app was restored when available'
fi

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u "$derived_data/Build/Products/Debug/Sleep.app" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u "$application_path" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "$installed_application"
/usr/bin/open "$installed_application"
if [ "$sign_identity" = "-" ]; then
    printf '%s\n' 'Installed local ad-hoc Sleep.app.'
else
    printf '%s\n' "Installed local Apple Development Sleep.app ($sign_identity)."
fi
