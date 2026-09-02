# Sleep

Sleep is a local macOS menu-bar app for switching the persistent system sleep
setting.

- **Turn off sleep** sets `disablesleep 1`.
- **Turn on sleep** sets `disablesleep 0`.
- On the first requested change, macOS asks for an administrator password once.
  It then saves a per-account rule limited to exactly those two `pmset` commands,
  so later launches and local builds do not ask again.
- The gear beside **Quit** opens Settings, with a daily schedule, Start at
  Login, and a visible administrator-permission status with an explicit repair
  action. A schedule runs only while Sleep is running; enabling Start at Login
  keeps it available after sign-in.
- No Developer ID certificate, helper, service, XPC connection, or background
  daemon is required.

## Structure

- **Sleep/App** owns the AppKit lifecycle and composes the feature with the
  system-policy implementation.
- **Sleep/Domain** contains the two policy values, error vocabulary, and
  UI-independent controller protocol and daily-schedule model.
- **Sleep/Features/Settings** owns the native settings-window shell, isolated
  schedule, Login Item, and permission sections, their protocol boundaries,
  shared layout/error presentation, and schedule coordination.
- **Sleep/Features/SleepMode/Menu** owns the menu state, actions, and strings.
- **Sleep/Features/SleepMode/StatusIcon** separates icon timing, timeline,
  rendering, SF Symbol component extraction, and status-button presentation.
- **Sleep/Platform/LoginItem** contains the sole Start-at-Login wrapper.
- **Sleep/Platform/Settings** persists the non-sensitive daily schedule.
- **Sleep/Platform/SystemSleep** contains the fixed pmset command boundary,
  parser, serialized verification transaction, permission-status check, and the
  sole privileged wrapper.
- **SleepTests** mirrors the feature and platform folders, with one test file
  per production responsibility.

Dependencies flow from App to Features and Platform; both layers use Domain.
The feature never depends on the concrete system-policy code.

Install the local app with:

~~~sh
/bin/sh scripts/install_local.sh
~~~

The menu bar uses an icon-only fallback, then switches to its verified icon
after reading the setting.
