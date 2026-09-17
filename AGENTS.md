# Sleep repository

- Keep the product as a single native AppKit menu-bar target plus `SleepTests`.
- The persistent policy has exactly two values: `/usr/bin/pmset -a disablesleep 0` and `1`.
- Only `Sleep/Platform/SystemSleep/PMSetCommandExecutor.swift` may start the read command.
- Only `Sleep/Platform/SystemSleep/PrivilegedPMSetAuthorization.c` may run the fixed privileged `pmset` command or use Authorization Services.
- Tests and builds must never change the host sleep policy.
- After completing user-requested changes, always build and install the app to `/Applications` using `scripts/install_local.sh` and launch it.
