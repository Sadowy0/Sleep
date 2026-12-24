#!/bin/sh

set -eu

project_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$project_root"

fail() {
    printf '%s\n' "error: Sleep structure: $1" >&2
    exit 1
}

require_directory() {
    [ -d "$project_root/$1" ] || fail "missing directory: $1"
}

require_file() {
    [ -f "$project_root/$1" ] || fail "missing file: $1"
}

for required_directory in \
    Sleep/App \
    Sleep/Domain \
    Sleep/Features/Focus \
    Sleep/Features/Settings \
    Sleep/Features/SleepMode/Menu \
    Sleep/Features/SleepMode/StatusIcon \
    Sleep/Platform/LoginItem \
    Sleep/Platform/PowerAssertion \
    Sleep/Platform/Settings \
    Sleep/Platform/SystemSleep \
    Sleep/Resources/Assets.xcassets \
    SleepTests/Domain \
    SleepTests/Features/Focus \
    SleepTests/Features/Settings \
    SleepTests/Platform \
    SleepTests/Platform/Settings \
    SleepTests/SleepMode/Menu \
    SleepTests/SleepMode/StatusIcon \
    scripts
do
    require_directory "$required_directory"
done

for required_file in \
    AGENTS.md \
    CHANGELOG.md \
    README.md \
    project.yml \
    Sleep/App/AppDelegate.swift \
    Sleep/App/main.swift \
    Sleep/Domain/SleepPolicy.swift \
    Sleep/Domain/SleepPolicyControlling.swift \
    Sleep/Domain/SleepPolicyError.swift \
    Sleep/Domain/SleepSchedule.swift \
    Sleep/Features/Focus/DopplerFocusApplicationProvider.swift \
    Sleep/Features/Focus/FocusApplicationWorkspace.swift \
    Sleep/Features/Focus/FocusBackgroundThrottler.swift \
    Sleep/Features/Focus/FocusLowPowerModeCoordinator.swift \
    Sleep/Features/Focus/FocusPowerMonitor.swift \
    Sleep/Features/Focus/FocusSessionController.swift \
    Sleep/Features/Settings/HourAccessibilityElement.swift \
    Sleep/Features/Settings/FocusApplicationResourceSort.swift \
    Sleep/Features/Settings/FocusApplicationSettingsSection.swift \
    Sleep/Features/Settings/HourTimelineGeometry.swift \
    Sleep/Features/Settings/HourTimelineView.swift \
    Sleep/Features/Settings/PresetPillButton.swift \
    Sleep/Features/Settings/SettingsServices.swift \
    Sleep/Features/Settings/SleepLoginItemSettingsSection.swift \
    Sleep/Features/Settings/SleepPermissionSettingsSection.swift \
    Sleep/Features/Settings/SleepScheduleCoordinator.swift \
    Sleep/Features/Settings/SleepScheduleManaging.swift \
    Sleep/Features/Settings/SleepScheduleSettingsSection.swift \
    Sleep/Features/Settings/SleepSettingsErrorPresenter.swift \
    Sleep/Features/Settings/SleepSettingsSectionLayout.swift \
    Sleep/Features/Settings/SleepSettingsStrings.swift \
    Sleep/Features/Settings/SleepSettingsWindowController.swift \
    Sleep/Features/SleepMode/Menu/SleepMenuController.swift \
    Sleep/Features/SleepMode/Menu/SleepMenuLoginItemController.swift \
    Sleep/Features/SleepMode/Menu/SleepMenuSystemEventObserver.swift \
    Sleep/Features/SleepMode/Menu/SleepStatusItemGestureRecognizer.swift \
    Sleep/Features/SleepMode/Menu/SleepModeStrings.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarAnchorTracker.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarBadgeArtwork.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockController.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockLayout.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockView.swift \
    Sleep/Features/SleepMode/StatusIcon/FocusMenuBarGlyphPlacement.swift \
    Sleep/Features/SleepMode/StatusIcon/SleepModeIconFactory.swift \
    Sleep/Features/SleepMode/StatusIcon/SleepModeIconGlyphExtractor.swift \
    Sleep/Features/SleepMode/StatusIcon/SleepModeIconTimeline.swift \
    Sleep/Features/SleepMode/StatusIcon/SleepStatusIconAnimationDriver.swift \
    Sleep/Features/SleepMode/StatusIcon/SleepStatusIconPresenter.swift \
    Sleep/Resources/Info.plist \
    Sleep/Resources/Localizable.xcstrings \
    Sleep/Platform/LoginItem/LoginItemController.swift \
    Sleep/Platform/PowerAssertion/SleepAssertionController.swift \
    Sleep/Platform/Settings/FocusApplicationTargetStore.swift \
    Sleep/Platform/Settings/FocusEnergySettingsStore.swift \
    Sleep/Platform/Settings/SleepScheduleStore.swift \
    Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c \
    Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.h \
    Sleep/Platform/SystemSleep/PMSetCommand.swift \
    Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift \
    Sleep/Platform/SystemSleep/PMSetOutputParser.swift \
    Sleep/Platform/SystemSleep/SystemSleepPermissionController.swift \
    Sleep/Platform/SystemSleep/SystemSleepPolicyStore.swift \
    Sleep/Platform/SystemSleep/SystemSleepPolicyController.swift \
    SleepTests/Domain/SleepScheduleTests.swift \
    SleepTests/Features/Focus/FocusBackgroundThrottlerTests.swift \
    SleepTests/Features/Focus/FocusLowPowerModeCoordinatorTests.swift \
    SleepTests/Features/Focus/FocusSessionControllerTests.swift \
    SleepTests/Features/Settings/SleepScheduleCoordinatorPresetTests.swift \
    SleepTests/Features/Settings/SleepScheduleCoordinatorTests.swift \
    SleepTests/Platform/Settings/SleepScheduleStoreTests.swift \
    SleepTests/Platform/Settings/FocusEnergySettingsStoreTests.swift \
    SleepTests/Platform/PowerAssertion/SleepAssertionControllerTests.swift \
    SleepTests/Platform/SystemSleepPolicyStoreTests.swift \
    SleepTests/SleepMode/Menu/SleepMenuControllerEventsTests.swift \
    SleepTests/SleepMode/Menu/SleepMenuControllerTests.swift \
    SleepTests/SleepMode/StatusIcon/FocusMenuBarDockLayoutTests.swift \
    SleepTests/SleepMode/StatusIcon/SleepModeIconFactoryTests.swift \
    SleepTests/SleepMode/StatusIcon/SleepModeIconTimelineTests.swift \
    SleepTests/SleepMode/StatusIcon/SleepStatusIconPresenterTests.swift \
    scripts/install_local.sh \
    scripts/run_ci.sh \
    scripts/verify_project_structure.sh
do
    require_file "$required_file"
done

[ ! -e "$project_root/build" ] || fail "build artifacts must not live in the repository"

for retired_path in \
    .github \
    Sources \
    config \
    docs \
    variants \
    Sleep/Platform/PowerService \
    scripts/build_and_run.sh
do
    [ ! -e "$project_root/$retired_path" ] || fail "retired path remains: $retired_path"
done

/bin/sh -n \
    "$project_root/scripts/install_local.sh" \
    "$project_root/scripts/run_ci.sh" \
    "$project_root/scripts/verify_project_structure.sh" ||
    fail "invalid shell script syntax"

if rg -n -F '/usr/bin/open -n' "$project_root/scripts/install_local.sh" >/dev/null
then
    fail "temporary app bundles must not be launched as a second instance"
fi

if rg -n '^@main' "$project_root/Sleep/App" >/dev/null
then
    fail "the menu-bar app must use the explicit AppKit entry point"
fi

rg -q -F 'application.delegate = appDelegate' "$project_root/Sleep/App/main.swift" ||
    fail "main.swift must assign the AppKit delegate"
rg -q -F 'application.run()' "$project_root/Sleep/App/main.swift" ||
    fail "main.swift must run the AppKit event loop"
rg -q -F 'XCTestConfigurationFilePath' "$project_root/Sleep/App/AppDelegate.swift" ||
    fail "the app must skip schedule execution in the XCTest host"
rg -q -F 'if !Self.isRunningUnitTests' "$project_root/Sleep/App/AppDelegate.swift" ||
    fail "the schedule coordinator must be guarded in the XCTest host"

/usr/bin/plutil -lint "$project_root/Sleep/Resources/Info.plist" >/dev/null ||
    fail "invalid Info.plist"

command -v rg >/dev/null 2>&1 || fail "ripgrep is required"
[ -x /usr/bin/python3 ] || fail "Python 3 is required"

# Enforce clean code rule: every Swift, C, and H file must be strictly under 400 lines of code
for src in $(find Sleep SleepTests -type f \( -name '*.swift' -o -name '*.c' -o -name '*.h' \)); do
    line_count=$(wc -l < "$src" | tr -d ' ')
    if [ "$line_count" -ge 400 ]; then
        fail "file $src has $line_count lines (maximum permitted is 399 lines)"
    fi
done

expected_application_sources='Sleep/App/AppDelegate.swift
Sleep/App/main.swift
Sleep/Domain/SleepPolicy.swift
Sleep/Domain/SleepPolicyControlling.swift
Sleep/Domain/SleepPolicyError.swift
Sleep/Domain/SleepSchedule.swift
Sleep/Features/Focus/DopplerFocusApplicationProvider.swift
Sleep/Features/Focus/FocusApplicationWorkspace.swift
Sleep/Features/Focus/FocusBackgroundThrottler.swift
Sleep/Features/Focus/FocusLowPowerModeCoordinator.swift
Sleep/Features/Focus/FocusPowerMonitor.swift
Sleep/Features/Focus/FocusSessionController.swift
Sleep/Features/Settings/FocusApplicationResourceSort.swift
Sleep/Features/Settings/FocusApplicationSettingsSection.swift
Sleep/Features/Settings/HourAccessibilityElement.swift
Sleep/Features/Settings/HourTimelineGeometry.swift
Sleep/Features/Settings/HourTimelineView.swift
Sleep/Features/Settings/PresetPillButton.swift
Sleep/Features/Settings/SettingsServices.swift
Sleep/Features/Settings/SleepLoginItemSettingsSection.swift
Sleep/Features/Settings/SleepPermissionSettingsSection.swift
Sleep/Features/Settings/SleepScheduleCoordinator.swift
Sleep/Features/Settings/SleepScheduleManaging.swift
Sleep/Features/Settings/SleepScheduleSettingsSection.swift
Sleep/Features/Settings/SleepSettingsErrorPresenter.swift
Sleep/Features/Settings/SleepSettingsSectionLayout.swift
Sleep/Features/Settings/SleepSettingsStrings.swift
Sleep/Features/Settings/SleepSettingsWindowController.swift
Sleep/Features/SleepMode/Menu/SleepMenuController.swift
Sleep/Features/SleepMode/Menu/SleepMenuLoginItemController.swift
Sleep/Features/SleepMode/Menu/SleepMenuSystemEventObserver.swift
Sleep/Features/SleepMode/Menu/SleepModeStrings.swift
Sleep/Features/SleepMode/Menu/SleepStatusItemGestureRecognizer.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarAnchorTracker.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarBadgeArtwork.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockController.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockLayout.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarDockView.swift
Sleep/Features/SleepMode/StatusIcon/FocusMenuBarGlyphPlacement.swift
Sleep/Features/SleepMode/StatusIcon/SleepModeIconFactory.swift
Sleep/Features/SleepMode/StatusIcon/SleepModeIconGlyphExtractor.swift
Sleep/Features/SleepMode/StatusIcon/SleepModeIconTimeline.swift
Sleep/Features/SleepMode/StatusIcon/SleepStatusIconAnimationDriver.swift
Sleep/Features/SleepMode/StatusIcon/SleepStatusIconPresenter.swift
Sleep/Platform/LoginItem/LoginItemController.swift
Sleep/Platform/PowerAssertion/SleepAssertionController.swift
Sleep/Platform/Settings/FocusApplicationTargetStore.swift
Sleep/Platform/Settings/FocusEnergySettingsStore.swift
Sleep/Platform/Settings/SleepScheduleStore.swift
Sleep/Platform/SystemSleep/PMSetCommand.swift
Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift
Sleep/Platform/SystemSleep/PMSetOutputParser.swift
Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c
Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.h
Sleep/Platform/SystemSleep/SystemSleepPermissionController.swift
Sleep/Platform/SystemSleep/SystemSleepPolicyController.swift
Sleep/Platform/SystemSleep/SystemSleepPolicyStore.swift'
actual_application_sources=$(
    find Sleep -type f \( -name '*.swift' -o -name '*.c' -o -name '*.h' \) -print |
        LC_ALL=C sort
)
[ "$actual_application_sources" = "$expected_application_sources" ] ||
    fail "unexpected application source layout"

expected_test_sources='SleepTests/Domain/SleepScheduleTests.swift
SleepTests/Features/Focus/FocusBackgroundThrottlerTests.swift
SleepTests/Features/Focus/FocusLowPowerModeCoordinatorTests.swift
SleepTests/Features/Focus/FocusSessionControllerTests.swift
SleepTests/Features/Settings/SleepScheduleCoordinatorPresetTests.swift
SleepTests/Features/Settings/SleepScheduleCoordinatorTests.swift
SleepTests/Platform/PowerAssertion/SleepAssertionControllerTests.swift
SleepTests/Platform/Settings/FocusApplicationTargetStoreTests.swift
SleepTests/Platform/Settings/FocusEnergySettingsStoreTests.swift
SleepTests/Platform/Settings/SleepScheduleStoreTests.swift
SleepTests/Platform/SystemSleepPolicyStoreTests.swift
SleepTests/SleepMode/Menu/SleepMenuControllerEventsTests.swift
SleepTests/SleepMode/Menu/SleepMenuControllerTests.swift
SleepTests/SleepMode/StatusIcon/FocusMenuBarDockLayoutTests.swift
SleepTests/SleepMode/StatusIcon/SleepModeIconFactoryTests.swift
SleepTests/SleepMode/StatusIcon/SleepModeIconTimelineTests.swift
SleepTests/SleepMode/StatusIcon/SleepStatusIconPresenterTests.swift'
actual_test_sources=$(find SleepTests -type f -name '*.swift' -print | LC_ALL=C sort)
[ "$actual_test_sources" = "$expected_test_sources" ] ||
    fail "unexpected test source layout"

if rg -n '^import (AppKit|Cocoa|Security)' "$project_root/Sleep/Domain" >/dev/null
then
    fail "Domain must not depend on AppKit or authorization APIs"
fi

if rg -n 'PMSet|SystemSleepPolicy' "$project_root/Sleep/Features" >/dev/null
then
    fail "SleepMode must depend on the policy protocol, not the system implementation"
fi

for prohibited in \
    'NSXPCConnection' \
    'NSXPCListener' \
    'SleepPowerService' \
    'Developer ID' \
    '/usr/bin/osascript'
do
    if rg -n -F "$prohibited" Sleep >/dev/null
    then
        fail "retired or unsafe mechanism remains: $prohibited"
    fi
done

login_item_calls=$(rg -l -F 'SMAppService' Sleep || true)
[ "$login_item_calls" = 'Sleep/Platform/LoginItem/LoginItemController.swift' ] ||
    fail "SMAppService is permitted only in the login-item wrapper"

service_management_imports=$(rg -l '^import ServiceManagement' Sleep || true)
[ "$service_management_imports" = 'Sleep/Platform/LoginItem/LoginItemController.swift' ] ||
    fail "ServiceManagement is permitted only in the login-item wrapper"

process_calls=$(rg -l --glob '*.swift' '\bProcess[[:space:]]*\(' Sleep || true)
[ "$process_calls" = 'Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift' ] ||
    fail "Process is permitted only in PMSetCommandExecutor.swift"

pmset_path_calls=$(rg -l -F '/usr/bin/pmset' Sleep | LC_ALL=C sort || true)
expected_pmset_path_calls='Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift
Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c'
[ "$pmset_path_calls" = "$expected_pmset_path_calls" ] ||
    fail "pmset path is permitted only in the fixed executor and authorization wrapper"

authorization_calls=$(rg -l -F 'AuthorizationExecuteWithPrivileges' Sleep || true)
[ "$authorization_calls" = 'Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c' ] ||
    fail "administrator execution is permitted only in the fixed C wrapper"

if rg -n 'PMSetCommandExecutor|SystemSleepPolicyController|SleepExecutePMSetAsAdministrator' \
    SleepTests >/dev/null
then
    fail "tests must not instantiate production command or authorization boundaries"
fi

sudo_path_calls=$(rg -l -F '/usr/bin/sudo' Sleep || true)
[ "$sudo_path_calls" = 'Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c' ] ||
    fail "sudo is permitted only for the fixed C policy wrapper"

shell_path_calls=$(rg -l -F '/bin/sh' Sleep || true)
[ "$shell_path_calls" = 'Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c' ] ||
    fail "the fixed authorization installer is the only app code permitted to use the shell"

sudoers_path_calls=$(rg -l -F '/private/etc/sudoers.d/sleepmode-pmset' Sleep || true)
[ "$sudoers_path_calls" = 'Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c' ] ||
    fail "the persistent authorization rule is permitted only in the fixed C wrapper"

rg -q -F 'ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -b lowpowermode 0, /usr/bin/pmset -b lowpowermode 1' \
    "$project_root/Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c" ||
    fail "the authorization rule must allow only fixed sleep-policy and battery Low Power Mode commands"

/usr/bin/python3 - "$project_root" <<'PY' ||
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
project = (root / "Sleep.xcodeproj" / "project.pbxproj").read_text(encoding="utf-8")
target_names = set(
    name.strip().strip('"')
    for name in re.findall(
        r"isa = PBXNativeTarget;.*?\n\s*name = ([^;]+);",
        project,
        flags=re.DOTALL,
    )
)
expected_targets = {"Sleep", "SleepTests"}
if target_names != expected_targets:
    raise SystemExit(
        f"Xcode targets differ: expected {sorted(expected_targets)}, found {sorted(target_names)}"
    )
if "main.swift in Sources" not in project:
    raise SystemExit("the explicit AppKit entry point is not in the Sleep target")

catalog = json.loads((root / "Sleep/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))
catalog_keys = set(catalog["strings"])
source_keys = set()
for source in (root / "Sleep").rglob("*.swift"):
    source_keys.update(re.findall(r'String\(localized:\s*"([^"]+)"', source.read_text()))
missing_keys = source_keys - catalog_keys
if missing_keys:
    raise SystemExit(f"missing string catalog keys: {sorted(missing_keys)}")
PY
    fail "project or localization contract failed"

printf '%s\n' 'Sleep structure validation passed.'
