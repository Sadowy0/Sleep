# Sleep

Sleep is a **free, open-source** (MIT) native macOS menu-bar utility for controlling system sleep (`pmset disablesleep`) without cluttering your menu bar.

![Sleep docked onto the macOS system Focus icon with its direct menu and 24-hour schedule](Media/hero-focus-dock.png)

## How It Works

Instead of sitting next to your other icons permanently, **Sleep docks directly onto the macOS system Focus crescent moon** (with a graceful standalone menu-bar icon fallback whenever Accessibility permission is not yet enabled):

- **Scroll or swipe over the Focus icon** (vertically or horizontally) to toggle system sleep once per gesture. Trackpad momentum is ignored; wheel ticks within 250 ms count as one gesture.
- **System sleep ON (normal):** no Sleep badge is drawn — you see only the clean macOS Focus moon.
- **System sleep OFF (Mac stays awake):** a tiny non-touching sun badge animates clockwise into the top-right hollow of the Focus crescent moon (`0.40 s` draw-in / `0.22 s` retract, respecting Reduce Motion, zero idle CPU).
- **Left-click the sun badge** (or fallback status icon) to open the **direct menu** with **Focus application** (symmetrical upright icon row, blue accent on the selected app only) and **Daily Schedule** — no extra intermediate menu, no `Turn on sleep` item, and no `Hide other apps` clutter.
- **Right-click / Control-click** opens the compact context menu (**Start at login** and **Quit Sleep**).

| Direct menu (compact) | Daily Schedule expanded | Focus dock & context menu |
| --- | --- | --- |
| ![Compact direct menu with Focus application and Daily Schedule toggle](Media/menu-focus-collapsed.png) | ![Expanded Daily Schedule 24-hour timeline with hover badge and quick presets](Media/menu-daily-schedule.png) | ![System Focus dock states and right-click context menu](Media/menubar-states.png) |

## Features

- **System Sleep Toggle (`pmset disablesleep`)**:
  - **Sleep OFF** runs `/usr/bin/pmset -a disablesleep 1` (keeps your Mac awake).
  - **Sleep ON** runs `/usr/bin/pmset -a disablesleep 0` (restores normal system sleep).
  - On the first change, macOS asks for an administrator password once and installs an atomic, `visudo`-verified rule at `/private/etc/sudoers.d/sleepmode-pmset` limited to those two exact sleep commands plus `/usr/bin/pmset -b lowpowermode 0` or `1` for optional battery-aware Focus sessions.
- **Focus Application**:
  - Pick any running app icon directly in the menu (shows up to 6 running regular apps) to hold an idle-sleep assertion that ends automatically when that app closes (or on low battery / serious thermal state).
- **Daily Schedule**:
  - Interactive 24-hour bar timeline: click or drag to toggle hours between **ON** (blue, normal sleep allowed) and **OFF** (dimmed, Mac kept awake).
  - Includes an instant `XX:00` hover badge, an **ON / OFF** legend, current-hour indicator dot, and full keyboard navigation (`Arrow keys`, `Shift + Arrows`, `Space / Return`).
  - **Quick duration presets (`1h`, `2h`, `3h`, `6h`, `8h`)** and **named templates (`Night`, `Day`, `Work`, `Home`, `Clear`)** presented in rounded native segmented capsules with active-preset accent highlighting (duration wraps past midnight; `Clear` dims when all 24 hours are already on).
  - Collapses cleanly when toggled off and reverts state with an alert if saving fails.
- **Apple Shortcuts & Siri**:
  - Native `AppIntents` (`ToggleSleepModeIntent`, `SetSleepModeIntent`, `GetSleepStatusIntent`) and Siri phrases via `AppShortcutsProvider`.
- **9 Languages & RTL Support**:
  - English (`en`), Polish (`pl`), German (`de`), Spanish (`es`), French (`fr`), Italian (`it`), Brazilian Portuguese (`pt-BR`), Ukrainian (`uk`), and Japanese (`ja`), with mirrored RTL timeline layout and localized numerals.
- **Accessibility & Efficiency**:
  - Full VoiceOver support (`HourAccessibilityElement` exposes each hour as a `.checkBox`), transition announcements, custom focus rings, and **Reduce Motion** support.
  - Zero `pmset` polling, zero daemons, zero XPC helpers, zero telemetry. When Accessibility trust is enabled, a lightweight utility check tracks only the Focus icon coordinates so the badge stays aligned (including across menu-bar overflow `>>` and notches).
  - Swift 6 with complete strict concurrency checking and a CI-enforced `< 400` lines limit per source file.

## Requirements

- **macOS 15 or later** (Apple Silicon or Intel)
- **Xcode** (command-line tools / Xcode build environment) to build locally
- **Optional:** [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you edit `project.yml`

## Installation

1. Clone the repository:

```sh
git clone https://github.com/Sadowy0/Sleep.git
cd Sleep
```

2. Build, sign (using your local `Apple Development` certificate if available, ad-hoc fallback), install to `/Applications/Sleep.app`, and launch it:

```sh
./scripts/install_local.sh
```

3. **Enable Focus-icon docking (one-time):**
   - Open **System Settings → Privacy & Security → Accessibility** and enable **Sleep** (`/Applications/Sleep.app`).
   - This lets Sleep read the position of the system Focus moon and attach the tiny animated sun badge and scroll/swipe toggle to it. Without Accessibility access, Sleep still works normally using its fallback standalone menu-bar icon.
   - *Note:* `scripts/install_local.sh` picks a deterministic `Apple Development` certificate and unregisters `Debug`/`Release` build copies from LaunchServices so macOS preserves Accessibility permission across rebuilds (ad-hoc fallback may ask you to re-toggle it).

4. **First sleep toggle (one-time):**
   - Scroll over the Focus icon (or fallback icon). macOS asks for your administrator password once to install the narrowly scoped sudoers rule; subsequent toggles and schedule transitions run silently.

## Verification & CI

Run the structure validator (line limits, exact source lists, localization keys, and security boundaries):

```sh
./scripts/verify_project_structure.sh
```

Run the full CI check (shell syntax, structure rules, unit tests with coverage, and Release build):

```sh
./scripts/run_ci.sh
```

> **Note:** `Sleep` sets `LSMultipleInstancesProhibited = true`, so `scripts/run_ci.sh` executes hosted unit tests in a single test runner while keeping parallel compilation (`-jobs`).

## Architecture

- **Sleep/App**: AppKit entry point (`main.swift`), `AppDelegate.swift`, App Intents, and Siri Shortcuts.
- **Sleep/Domain**: Pure Swift models (`SleepPolicy`, `SleepSchedule`, `SleepPolicyError`) and `SleepPolicyControlling`.
- **Sleep/Features/Focus**: App-anchored focus sessions, Doppler group matching, power/thermal safety monitors.
- **Sleep/Features/Settings**: `SleepSettingsWindowController`, `FocusApplicationSettingsSection`, `SleepScheduleSettingsSection`, `HourTimelineView`, `HourTimelineGeometry`, `HourAccessibilityElement`, `PresetPillButton`, `SleepScheduleCoordinator`, login item and permission sections.
- **Sleep/Features/SleepMode/Menu**: `SleepMenuController` (direct settings + context menus), `SleepStatusItemGestureRecognizer`, `SleepMenuSystemEventObserver`, `SleepModeStrings`.
- **Sleep/Features/SleepMode/StatusIcon**:
  - `FocusMenuBarAnchorTracker.swift`: Read-only AX probe for `com.apple.menuextra.focusmode` (`MenuBarAgent` / `ControlCenter`).
  - `FocusMenuBarDockLayout.swift`: Pure geometry, visibility checks, top-right badge placement, and anti-ghost rules.
  - `FocusMenuBarDockView.swift`: Vector template sun badge and borderless non-activating `NSPanel`.
  - `FocusMenuBarDockController.swift`: Settle/fade lifecycle and passive scroll-to-toggle monitor.
  - `SleepModeIconFactory.swift` / `SleepStatusIconPresenter.swift`: Animated standalone fallback icon.
- **Sleep/Platform**: `SMAppService` login wrapper, IOKit assertion wrapper, `UserDefaults` stores, fixed `pmset` executor/parser, and scoped C authorization installer.
- **SleepTests**: Unit tests mirroring domain, feature, Focus dock layout, menu, icon, and platform layers.

## License

Free and open source under the [MIT License](LICENSE). See [CHANGELOG.md](CHANGELOG.md) for release history.
