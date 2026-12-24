# Sleep

Sleep is a **free, open-source** (MIT) native macOS menu-bar utility for controlling system sleep (`pmset disablesleep`) without cluttering your menu bar.

![Sleep docked onto the macOS system Focus icon with its direct menu and 24-hour schedule](Media/hero-focus-dock.png)

## How It Works

Instead of sitting next to your other icons permanently, **Sleep docks directly onto the macOS system Focus icon or onto the system Battery icon** (with a graceful standalone menu-bar icon fallback whenever Accessibility permission is not yet enabled):

- **Choose Indicator placement (Focus or Battery) & color:** Toggle the visual indicator **ON/OFF** from the direct menu (even when hidden, the exact spot stays clickable and scrollable), switch between **Focus** and **Battery**, and pick from **5 vivid Display-P3 colors** (Green, Blue, Yellow, Red, White).
- **Battery mode (`%` & no `%`):** Displays a crisp black-outlined lightning bolt in your chosen color — compact right-side cutout when Battery percentage is shown, or large centered bolt when hidden (instantaneous `ByHost` + `cfprefsd` watcher).
- **Scroll or swipe over Focus or Battery** (vertically or horizontally) to toggle system sleep once per gesture. Trackpad momentum is ignored; wheel ticks within 250 ms count as one gesture.
- **System sleep ON (normal):** no Sleep badge is drawn (when Daily Schedule is off on Focus).
- **System sleep OFF (Mac stays awake):** on Focus, a compact lightning bolt badge animates into the top-right corner (`0.66 s` sky-to-ground strike, respecting Reduce Motion, zero idle CPU); on Battery, the solid colored bolt stays visible.
- **Daily Schedule ON:** on Focus, a refined solid clock badge stays visible in the top-right hollow regardless of the current sleep policy so you can always tell the schedule is active.
- **Left-click the indicator** (or fallback status icon) to open the **direct menu** with **Focus application** (horizontally scrollable multi-select icon row of non-system apps sorted heaviest-first on the left, selected apps pinned left, single-line live status with tooltip), **Daily Schedule**, and **Indicator** (ON/OFF toggle, Focus/Battery switch, 5 color swatches).
- **Right-click / Control-click** opens the compact context menu (**Start at login** and **Quit Sleep**).

| Direct menu (compact) | Daily Schedule expanded | Battery, Focus & colors |
| --- | --- | --- |
| ![Compact direct menu with Focus application, Daily Schedule, and Indicator](Media/menu-focus-collapsed.png) | ![Expanded Daily Schedule 24-hour timeline with blue clock badge on Focus](Media/menu-daily-schedule.png) | ![Battery % and no % comparison, 5 neon colors, Focus modes, and context menu](Media/menubar-states.png) |

## Features

- **System Sleep Toggle (`pmset disablesleep`)**:
  - **Sleep OFF** runs `/usr/bin/pmset -a disablesleep 1` (keeps your Mac awake).
  - **Sleep ON** runs `/usr/bin/pmset -a disablesleep 0` (restores normal system sleep).
  - Your manual Sleep mode choice is saved locally and restored on launch/reboot when Daily Schedule is off.
  - On the first change, macOS asks for an administrator password once and installs an atomic, `visudo`-verified rule at `/private/etc/sudoers.d/sleepmode-pmset` limited to those two exact sleep commands plus `/usr/bin/pmset -b lowpowermode 0` or `1` for optional battery-aware Focus sessions.
- **Focus Application (Multi-Select & Energy Reduction)**:
  - Pick **one or more non-system running apps** directly in the horizontally scrollable row (native `/System` / `com.apple.*` apps like Finder and Mail are excluded, while user Safari Web Apps like Messenger remain available).
  - Selected apps stay pinned on the left; unselected apps are sorted from **heaviest resource draw on the left** (`ri_energy_nj / uptime` watts with resident-memory tie-break and power tooltip).
  - Selecting **Doppler** covers the whole Doppler system (Manager plus all `.regular` and `.accessory` instances).
  - Never switches your active window/Space and never hides other apps' windows: background apps and idle processes are lowered invisibly via reversible `PRIO_DARWIN_BG` (`EXT_DARWINBG`) across process trees (Apple Silicon E-cores, I/O and timer coalescing), skipping apps with active CoreAudio output or power assertions, with a crash-safe PID-verified restore ledger and a 30s sweep paused while the screen sleeps.
  - Shows a **single-line live status** (active/waiting/paused reason, paused apps & thread count) with full details in the tooltip.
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
  - Zero `pmset` polling, zero daemons, zero XPC helpers, zero telemetry. When Accessibility trust is enabled, a cached read-only AX probe tracks only the Focus icon coordinates (adaptive `0.18s`/`1.5s`/`0.6s` cadence, paused when the display sleeps or session resigns active).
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
   - This lets Sleep read the position of the system Focus moon and attach the animated lightning bolt / clock badge and scroll/swipe toggle to it. Without Accessibility access, Sleep still works normally using its fallback standalone menu-bar icon.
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
  - `FocusMenuBarAnchorTracker.swift`: Read-only AX probe for `com.apple.menuextra.focusmode` (`MenuBarAgent` / `ControlCenter`), opportunistic read-only DoNotDisturb DB mode lookup (`mtime`-cached, silent fallback), AX foreground-alpha inactive check, and on-screen menu-bar bounds.
  - `FocusMenuBarDockLayout.swift`: Pure geometry, visibility checks (including Mission Control / auto-hide menu bar bounds), badge placement frames, and anti-ghost rules.
  - `FocusMenuBarGlyphPlacement.swift`: macOS 27 Focus glyph mapping (`book.closed.fill`, `apple.mindfulness`, `person.lanyardcard.fill`, `rocket.fill`, custom symbols) and per-symbol pixel-clearance solver.
  - `FocusMenuBarBadgeArtwork.swift`: Vector template lightning bolt and clock animation frames.
  - `FocusMenuBarDockView.swift`: Docked badge view, fallback glyph menu, and `.transient` borderless non-activating `NSPanel` (hides automatically in Mission Control / Exposé) with off-space recovery.
  - `FocusMenuBarDockController.swift`: Adaptive settle/fade lifecycle, screen-sleep/lock hiding, Focus-change notification observers, and passive scroll-to-toggle monitor.
  - `SleepModeIconFactory.swift` / `SleepStatusIconPresenter.swift`: Animated standalone fallback icon.
- **Sleep/Platform**: `SMAppService` login wrapper, IOKit assertion wrapper, `UserDefaults` stores, fixed `pmset` executor/parser, and scoped C authorization installer.
- **SleepTests**: Unit tests mirroring domain, feature, Focus dock layout, menu, icon, and platform layers.

## License

Free and open source under the [MIT License](LICENSE). See [CHANGELOG.md](CHANGELOG.md) for release history.
