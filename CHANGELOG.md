# Changelog

All notable changes to the **Sleep** project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Added
- **Indicator placement (Focus / Battery), ON/OFF toggle & 5 Display-P3 colors**: Added a direct **Indicator** section to the menu (`SleepIndicatorPlacementSection`) with an ON/OFF visibility toggle (preserving the clickable/scrollable hotspot when hidden), a `Focus | Battery` segmented switch, and 5 vivid Display-P3 color swatches (`Green`, `Blue`, `Yellow`, `Red`, `White`). Battery mode renders a black-outlined lightning bolt that switches instantaneously between the compact right-side cutout (`BatteryShowPercentage = true`) and the large centered bolt (`BatteryShowPercentage = false`) via a `ByHost` + `cfprefsd` watcher (`BatteryPercentageWatcher`).
- **System Focus icon docking**: Sleep tracks `com.apple.menuextra.focusmode` via `com.apple.MenuBarAgent` (with `ControlCenter` fallback), hides its standalone icon once docked, shows no badge while normal system sleep is enabled (unless Daily Schedule is on), animates a compact **lightning bolt** badge into the top-right hollow when sleep is disabled, and shows a refined solid **clock** badge (`25%` smaller) whenever Daily Schedule is enabled (vector template animations, Reduce Motion aware).
- **Mission Control hiding & per-mode Focus alignment**: Uses `.transient` panel behavior (replacing `.stationary`), checks on-screen layer-24 menu bar bounds, hides on sleep/lock, and recovers automatically if a panel ever drifts off the active Space. Resolves active macOS 27 Focus modes via AX labels, `mtime`-cached read-only DoNotDisturb DB lookup (silent fallback when unreadable), and AX foreground alpha, with individually cleared superscript offsets (`FocusMenuBarGlyphPlacement.swift`, `1.5 pt` gap) for `moon.fill`, `bed.double.fill`, `book.closed.fill`, `figure.run`, `apple.mindfulness`, `person.lanyardcard.fill`, `rocket.fill`, and custom Focus symbols.
- **Multi-select Focus Application & energy reduction**: Excludes native/system apps (keeping user Safari Web Apps like Messenger), supports multi-select with selected apps pinned left, horizontal scroll with no 6-icon cap, descending resource-usage sorting (`ri_energy_nj / uptime` watts, heaviest left), full Doppler system coverage (Manager + all `.regular`/`.accessory` instances), no Space/window focus switch and no hiding windows. Lowers background processes reversibly via `PRIO_DARWIN_BG` (`EXT_DARWINBG`) across process trees with CoreAudio/power-assertion protection, PID-verified crash recovery, 30s sweep paused on screen sleep, and a single-line localized status description with full tooltip.
- **Manual Sleep mode persistence**: Persists the chosen manual Sleep policy across relaunch/reboot when Daily Schedule is off.
- **Scroll/swipe-to-toggle over Focus**: Vertical or horizontal scrolling/swiping over the Focus icon band toggles sleep mode once per gesture (momentum ignored), keeping the badge aligned across menu-bar overflow (`>>`) and notched displays without popping back a ghost standalone icon.
- **Performance & stability**: Cached `AXUIElement` + `hostPID` lookup (`maxVisitedNodes = 80`), adaptive polling (`0.18s`/`1.5s`/`0.6s`) paused on `screensDidSleep`/`sessionDidResignActive`, non-blocking background resource & IPC queues, and `Start at login` approval tooltip.
- **Stable local signing**: `scripts/install_local.sh` deterministically selects an `Apple Development` certificate (ad-hoc fallback) and unregisters `Debug`/`Release` build copies from LaunchServices so Accessibility permission persists across rebuilds.
- **Unit tests**: Added `FocusBackgroundThrottlerTests` and updated `FocusMenuBarDockLayoutTests` covering `.bolt` / `.clock` badge styles, animated frame endpoints, coordinate conversion, notch/offscreen rejection, and anti-ghost docking behavior.

### Changed
- **Direct menu**: Left-clicking the lightning bolt/clock badge (or fallback icon) opens **Focus application** and **Daily Schedule** directly. Right-click / Control-click opens **Start at login** and **Quit Sleep**.
- **Daily Schedule polish**: Preserved the 24-hour bar chart and redesigned presets below it into rounded native segmented capsules (`1h–8h` and `Night–Clear`) with hairline separator, subtle secondary caption, active-preset accent highlighting, error rollback, and clean expanded/collapsed state handling.
- **CI & install scripts**: Switched `scripts/run_ci.sh` hosted tests to `-parallel-testing-enabled NO` to respect `LSMultipleInstancesProhibited = true` (keeping parallel `-jobs` compilation), and added the `~/.local/share/doppler/agent-bin/agent-trash` fallback in `scripts/install_local.sh`.

### Removed
- **Legacy main menu**: Removed `Turn on sleep`, `Turn off sleep`, `Focus Application >` (`FocusApplicationMenu.swift`), and `Sleep Settings…`.
- **Hide other apps option**: Removed the toggle from `Focus application` and defaulted `hidesOtherApplications` to `false` (and cleared it at launch) so apps are never hidden silently.

---

## [2.9.6] - 2026-12-21

- Click the moon to open the menu. Scroll in either direction to toggle once per gesture.
- Recover the status image after display changes and use a fallback when drawing fails.
- Bound noninteractive command waits, serialize output reads and restore Focus battery settings asynchronously on quit.
- Avoid recursive application scans when opening settings and discard superseded schedule reads.

## [2.9.5] - 2026-10-07

### Added
- **Battery-aware Doppler Focus**: enables macOS Low Power Mode only while Sleep Focus is active for Doppler, system sleep is blocked, and the Mac is on battery; restores the prior battery setting when any condition ends or Sleep quits.

## [2.9.4] - 2026-10-06

### Added
- **Doppler focus icon**: the Focus application chooser now includes one Doppler icon that selects all managed applications across Doppler instances.

## [2.9.3] - 2026-10-06

### Changed
- **Temporary power focus**: starting a Doppler focus session no longer changes the persistent system sleep setting; it holds only an idle-sleep assertion for the session and releases it on stop, completion, low battery, or critical thermals.

---

## [2.9.2] - 2026-10-06

### Changed
- **Lower-impact Doppler focus**: focus uses a temporary idle-sleep assertion, so the display may sleep and the user's persistent `pmset` setting is left unchanged. The assertion is released when the focus session ends or reaches a battery/thermal safety cutoff.

---

## [2.9.1] - 2026-10-06

### Changed
- **Doppler-wide application focus**: all applications launched from Doppler instance slots are treated as one focus target, including applications started while focus is active.

---

## [2.9.0] - 2026-09-20

### Added
- **Focus application icons**: choose one of the currently running regular apps directly in Sleep Settings. The choice is stored locally and a focus session ends when that app closes.
- **Process-scoped idle-sleep assertion**: Focus uses one IOKit assertion owned by Sleep, so the display may sleep normally and no global `pmset` setting is changed.

### Changed
- **Reliable menu-bar actions**: a left click directly starts or stops the focus session; a right or Control-click shows only Sleep Settings and Quit.
- **Single-copy local installation**: install and CI builds use temporary derived-data directories that are cleaned on exit; `/Applications/Sleep.app` is the only durable app bundle created by the scripts.

### Removed
- **Local event click monitor**: the former monitor could miss status-item clicks and has been removed.

---

## [2.8.1] - 2026-09-18

### Changed
- **Full-Slot Hover Detection on Timeline Bars**: `hoveredHourIndex(at:)` now activates as soon as the cursor enters any part of a slot column — not just the physical pill rect. Inactive (short) bars are now immediately highlighted on hover, eliminating the dead-zone above them.
- **Borderless Preset Buttons**: `PresetPillButton` no longer draws a background fill or stroke. Preset tokens (`1h`, `2h`, `3h`, `6h`, `8h`, `Night`, `Day`, `Work`, `Home`, `Clear`) are rendered as plain text labels with opacity feedback on hover/press.
- **Swift 6 Concurrency Fixes**:
  - `SleepStatusIconAnimationDriver`: fallback timer closure wrapped in `MainActor.assumeIsolated`.
  - `SleepMenuController`: replaced `NSApp` reference with `NSApplication.shared` in `NSAccessibility.post`.
  - `HourAccessibilityElement`: rebuilt from `NSAccessibilityElement` subclass to `NSObject + @preconcurrency NSAccessibilityElementProtocol` to eliminate actor-isolation conflicts.

---

## [2.8.0] - 2026-09-18

### Added
- **Full Clean Code Modularization (<400 Lines Enforcement)**:
  - Decomposed oversized files into single-responsibility units:
    - `HourTimelineGeometry.swift` (canvas geometry, milestone labels, hit-testing).
    - `HourAccessibilityElement.swift` (individual VoiceOver checkbox elements).
    - `PresetPillButton.swift` (interactive custom chip buttons).
    - `SleepMenuClickMonitor.swift` (NSEvent local click monitoring and routing).
    - `SleepScheduleCoordinatorPresetTests.swift` (timeline, presets, and UI tests).
    - `SleepMenuControllerEventsTests.swift` (system event observer and app intent tests).
  - Added automated CI enforcement in `scripts/verify_project_structure.sh` ensuring every Swift, C, and H file is strictly under 400 lines (all files are now under 380 lines).
- **RTL (Right-to-Left) Language Support**:
  - Full bidirectional layout support in `HourTimelineView`: mirrored slot positioning, right-to-left drawing, and mirrored arrow navigation for RTL writing systems.
- **Localized `NumberFormatter`**:
  - Replaced hardcoded milestone strings with dynamic `NumberFormatter` respecting localized numerals and zero-padding.
- **High-Contrast Typography & In-App Legibility**:
  - Replaced dimmed grey font on **OFF** and **ON** legend labels with pure bright white (`NSColor.white` / dynamic `labelColor`).
  - Section header `Quick presets (disable sleep):` rendered in bold, crisp white (`#FFFFFF`) with zero dimming.
- **Clean Duration Preset Tokens**:
  - Clean lowercase duration tokens: **`1h`**, **`2h`**, **`3h`**, **`6h`**, **`8h`**.
- **Quick Presets Explanatory Header**:
  - Added a dedicated section label directly above the duration buttons: `Quick presets (disable sleep):`, localized across all 9 supported languages (`en`, `pl`, `de`, `es`, `fr`, `it`, `pt-BR`, `uk`, `ja`).
- **Instant In-App Hover Badge & Clean Milestone Layout**:
  - Direct canvas-drawn capsule badge displaying exact hour (`XX:00`) immediately under the cursor with 0ms delay.
  - Eliminated redundant floating tooltip window in favor of the in-app badge.
  - Left micro-legend showing **ON** at the top (active sleep level) and **OFF** at the bottom (disabled sleep baseline).
  - Dynamic suppression of milestone labels (`00`, `06`, `12`, `18`, `23`) that collide with the hover badge.
- **Two-Tier Presets in Sleep Settings**:
  - **Quick Relative Hours (Top Row)**: `1h`, `2h`, `3h`, `6h`, `8h` turn sleep OFF for upcoming N hours starting from now, automatically wrapping around midnight.
  - **Named Templates (Bottom Row)**: `Night`, `Day`, `Work`, `Home`, and `Clear`.
- **Developer & CI Tools**:
  - Added `scripts/run_ci.sh` providing automated structure verification, test execution with code coverage metrics, and build validation.

### Changed
- **Unified Visual & Policy Semantics**:
  - **Blue (active)** = **Sleep is ON** (`.allowSystemSleep`).
  - **Dim/Grey (unselected)** = **Sleep is OFF** (`.preventSystemSleep` / Mac awake).
  - Aligned timeline bar tooltips, instant badge, VoiceOver value descriptions, and domain policy mappings.

### Removed
- **Background Polling Heartbeat**:
  - Completely removed recurring heartbeat timers and periodic `pmset` subprocess execution.
  - Converted to a 100% pure event-driven architecture utilizing native macOS notifications (`didWake`, `screensDidWake`, `sessionDidBecomeActive`, `menuWillOpen`) and one-shot schedule timers, achieving true **0.00% idle CPU** and zero MacBook battery drain.

---

## [2.7.0] - 2026-09-17

### Added
- **Apple Shortcuts & Siri Integration**:
  - Native `AppIntents` framework implementation: `ToggleSleepModeIntent`, `SetSleepModeIntent`, and `GetSleepStatusIntent`.
  - Pre-configured multilingual Siri phrases via `AppShortcutsProvider`.
- **Comprehensive VoiceOver Support**:
  - Added `HourAccessibilityElement` providing 24 distinct `.checkBox` child elements for individual hour slots in the timeline.
- **Expanded Localization**:
  - Added Italian (`it`), Brazilian Portuguese (`pt-BR`), Ukrainian (`uk`), and Japanese (`ja`) to String Catalog.

---

## [2.6.0] - 2026-09-02

### Added
- Frame-accurate status icon animation pipeline with `CADisplayLink` and SF Symbol path extraction.
- Atomic sudoers installation with `visudo` validation for privileged `pmset` commands.
- Apple `SMAppService` start-at-login integration.
