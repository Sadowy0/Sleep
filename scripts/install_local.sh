#!/bin/sh

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
derived_data=${SLEEP_DERIVED_DATA_PATH:-}
installed_application=/Applications/Sleep.app
staging_directory=$(mktemp -d /tmp/Sleep-install-staging.XXXXXX)

fail() {
    printf '%s\n' "error: Sleep install: $1" >&2
    exit 1
}

case "$staging_directory" in
    /tmp/Sleep-install-staging.*) ;;
    *) fail 'invalid staging directory' ;;
esac

cleanup() {
    [ ! -e "$staging_directory" ] || /bin/rm -rf "$staging_directory"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

/bin/sh "$project_root/scripts/verify_project_structure.sh"

build_release() {
    /usr/bin/xcodebuild \
        -project "$project_root/Sleep.xcodeproj" \
        -scheme Sleep \
        -configuration Release \
        -jobs 1 \
        "$@" \
        CODE_SIGN_STYLE=Manual \
        CODE_SIGN_IDENTITY=- \
        build
}

if [ -n "$derived_data" ]
then
    build_release -derivedDataPath "$derived_data"
    application_path="$derived_data/Build/Products/Release/Sleep.app"
else
    build_release
    built_products_directory=$(
        /usr/bin/xcodebuild \
            -project "$project_root/Sleep.xcodeproj" \
            -scheme Sleep \
            -configuration Release \
            -showBuildSettings |
            /usr/bin/awk '/^[[:space:]]*TARGET_BUILD_DIR = / { sub(/^[[:space:]]*TARGET_BUILD_DIR = /, ""); print; exit }'
    )
    [ -n "$built_products_directory" ] || fail 'could not locate the Release build product'
    application_path="$built_products_directory/Sleep.app"
fi
[ -d "$application_path" ] || fail 'missing local Release app'
[ ! -L "$installed_application" ] || fail 'installation destination must not be a symbolic link'
[ ! -e "$installed_application" ] || [ -d "$installed_application" ] ||
    fail 'installation destination exists but is not an app bundle'

staged_application="$staging_directory/Sleep.app"
backup_application="$staging_directory/Previous Sleep.app"
/usr/bin/ditto "$application_path" "$staged_application"
/usr/bin/codesign --force --deep --sign - "$staged_application"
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
    -u "$application_path" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "$installed_application"
/usr/bin/open "$installed_application"
printf '%s\n' 'Installed local ad-hoc Sleep.app.'
