# Sleep

Sleep is a native, minimalist macOS menu-bar app for toggling the persistent system sleep setting (`pmset disablesleep`).

- **Click the moon** to open the main menu. Right-click or Control-click for login and quit options. Drag down for settings.
- **Scroll vertically over the moon** in either direction to toggle sleep once per gesture. Trackpad momentum is ignored. Wheel events less than 250 ms apart count as one gesture.
- **Turn off sleep** sets `/usr/bin/pmset -a disablesleep 1` (keeps your Mac awake).
- **Turn on sleep** sets `/usr/bin/pmset -a disablesleep 0` (allows normal system sleep).
- On the first requested change, macOS asks for an administrator password once. Sleep safely installs an atomic sudoers rule limited to the two sleep commands and `/usr/bin/pmset -b lowpowermode 0` or `1` for Doppler Focus (`/private/etc/sudoers.d/sleepmode-pmset`), verified with `visudo`. Subsequent launches, builds, and schedule triggers execute silently without password prompts.
- **Sleep Settings…** opens a native inline menu with:
  - **Daily Schedule**: An interactive 24-hour bar timeline. Click or drag to set hours when sleep should be allowed (blue, **ON**) vs prevented (dimmed, **OFF** / Mac awake). Features instant canvas-drawn in-app hover badges (`XX:00`), an **ON / OFF** micro-legend, a real-time current hour indicator dot, and full keyboard navigation (`Arrow keys`, `Shift + Arrows` range selection, `Space / Return`). Collapses seamlessly when disabled.
  - **Quick Duration Presets (`1h`, `2h`, `3h`, `6h`, `8h`)**: Instantly disables sleep for the upcoming N hours starting from now, automatically wrapping around midnight.
  - **Named Schedule Templates**: One-click templates for **Night** (sleep OFF 23:00–07:00), **Day** (sleep OFF 08:00–20:00), **Work** (sleep OFF 09:00–17:00), **Home** (sleep OFF 17:00–23:00), and **Clear** (resets all 24 hours to normal sleep ON).
  - **Preset Buttons**: Borderless plain-text controls (`PresetPillButton`) with responsive hover/press feedback and pointer cursors.
  - **Start at login**: Native `SMAppService` integration keeping the schedule active across user sessions.
  - **Administrator permission**: Live permission verification with a one-click repair action.
- **Apple Shortcuts & Siri**:
  - Native `AppIntents` support (`ToggleSleepModeIntent`, `SetSleepModeIntent`, `GetSleepStatusIntent`).
  - Pre-configured Siri phrases via `AppShortcutsProvider` (*"Toggle Sleep"*, *"Check Sleep"*).
  - Returns boolean outputs for building automation in the Shortcuts app.
- **Multi-Language & RTL Localization**:
  - Full native translations in **English (`en`)**, **Polish (`pl`)**, **German (`de`)**, **Spanish (`es`)**, **French (`fr`)**, **Italian (`it`)**, **Brazilian Portuguese (`pt-BR`)**, **Ukrainian (`uk`)**, and **Japanese (`ja`)** via Apple String Catalogs (`Localizable.xcstrings`).
  - Bidirectional layout support for **Right-to-Left (RTL)** languages with mirrored geometry and navigation.
  - Dynamic localized numeral formatting via `NumberFormatter`.
- **Accessibility & Inclusive Design**:
  - Full VoiceOver support: custom `HourAccessibilityElement` exposes each 24-hour segment as an individual `.checkBox` with precise screen coordinates, localized time ranges, dynamic values, and activation actions.
  - Dynamic background transition announcements via VoiceOver (`NSAccessibility.announcementRequested`).
  - Keyboard range selection with `Shift + Arrow` keys and custom focus ring masks.
  - Respects macOS accessibility settings, including **Reduce Motion** (`NSWorkspace.accessibilityDisplayShouldReduceMotion`).
- **Security, Battery & Efficiency**:
  - Single AppKit target plus unit tests.
  - Zero background daemons, zero helper services, zero XPC connections, zero Developer ID requirements.
  - **100% Event-Driven & Zero Battery Drain**: Zero background polling or timers. The app relies exclusively on macOS system event notifications (`didWake`, `screensDidWake`, `sessionDidBecomeActive`, `menuWillOpen`) and precise one-shot schedule timers, yielding **0.00% idle CPU** and zero impact on MacBook battery life.
  - **Ephemeral 0.48s Animations**: `CADisplayLink` drivers only run during user-triggered state transitions and are immediately invalidated, with pre-rendered frame caches avoiding real-time GPU/CPU rasterization.
  - Swift 6 with complete strict concurrency checking (`SWIFT_STRICT_CONCURRENCY: complete`) and native `async/await` domain protocols.
  - Strict Clean Code standard: **100% of source files are under 400 lines of code** (automatically enforced in CI).

## Architecture

- **Sleep/App**: AppKit entry point (`main.swift`), application delegate (`AppDelegate.swift`), App Intents, and Siri Shortcuts.
- **Sleep/Domain**: Domain models (`SleepPolicy`, `SleepSchedule`, `SleepPolicyError`), protocols (`SleepPolicyControlling`), and notification definitions. Pure Swift Foundation, free of UI or Security dependencies.
- **Sleep/Features/Settings**:
  - `HourTimelineView.swift` & `HourTimelineGeometry.swift`: Interactive 24-hour bar canvas, geometry math, and drawing.
  - `HourAccessibilityElement.swift`: VoiceOver accessibility element per hour slot.
  - `PresetPillButton.swift`: Borderless preset button with hover/press feedback and pointer cursor.
  - `SleepScheduleSettingsSection.swift`: Daily schedule section layout, toggle, and preset handlers.
  - `SleepSettingsSectionLayout.swift`: Reusable settings section layouts and accessible switches (`CompactToggleSwitch`, `AccessibleToggleSwitch`).
  - `SleepScheduleCoordinator.swift`: Schedule timing, transitions, host policy snapshotting, and restoration.
  - `SleepLoginItemSettingsSection.swift` & `SleepPermissionSettingsSection.swift`: Permission and login item sections.
- **Sleep/Features/SleepMode/Menu**:
  - `SleepMenuController.swift`: Menu lifecycle, state machine, and policy actions.
  - `SleepStatusItemGestureRecognizer.swift`: Decoupled left/right click event interception and routing.
  - `SleepMenuSystemEventObserver.swift`: Decoupled system sleep, wake, screen, and session lifecycle observers.
  - `SleepModeStrings.swift`: Localized menu and status string accessors.
- **Sleep/Features/SleepMode/StatusIcon**: Frame-accurate status icon animations (`CADisplayLink` driver, timeline interpolator, SF Symbol glyph extractor, and icon caching).
- **Sleep/Platform/LoginItem**: Apple `ServiceManagement` (`SMAppService`) login item wrapper.
- **Sleep/Platform/Settings**: Non-sensitive daily schedule persistence via `UserDefaultsSleepScheduleStore`.
- **Sleep/Platform/SystemSleep**: Fixed, unchangeable command execution (`PMSetCommandExecutor`), output parser (`PMSetOutputParser`), serialized verification store (`SystemSleepPolicyStore`), and privileged C authorization wrapper (`PrivilegedPMSetAuthorization.c`).
- **SleepTests**: Comprehensive unit test suite mirroring the feature and platform layers.

## Build and Installation

To verify project structure, clean code line limits, and rules:

```sh
./scripts/verify_project_structure.sh
```

To run full automated CI checks (shell syntax, structure verification, unit tests with code coverage, and Release build):

```sh
./scripts/run_ci.sh
```

To install and launch locally in `/Applications/Sleep.app`:

```sh
./scripts/install_local.sh
```

For release notes and version history, see [CHANGELOG.md](CHANGELOG.md).
