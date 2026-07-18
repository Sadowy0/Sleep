import Cocoa

/// Core controller — mirrors the behaviour of the original Sleep binary:
///   • sudoers entry created once (one admin password prompt, never again)
///   • menu item shows current state via NSControl.StateValue (.on / .off)
///   • menu item is disabled while a toggle is in progress
///   • tooltip on the status-item button
///   • user notification on first launch ("Sleep remains available from the menu bar.")
class SleepModeController: NSObject, NSMenuDelegate {

    // MARK: - Constants

    private static let sudoersPath = "/private/etc/sudoers.d/sleepmode-pmset"

    // MARK: - Properties

    private let statusItem: NSStatusItem
    private var menu: NSMenu!
    private var sleepModeMenuItem: NSMenuItem!

    private var isWorking  = false

    private(set) var isSleepBlocked: Bool = false {
        didSet { onChange() }
    }

    // MARK: - Init

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
        super.init()
        buildMenu()
        // NOTE: didSet does not fire during init, so we update UI explicitly.
        isSleepBlocked = readCurrentState()
        applyButtonStyle()
        updateMenuItem()
        showLaunchNotificationIfNeeded()
    }

    // MARK: - Menu

    private func buildMenu() {
        menu = NSMenu()
        menu.delegate = self

        sleepModeMenuItem = NSMenuItem(
            title: isSleepBlocked ? L10n.turnOnSleep : L10n.turnOffSleep,
            action: #selector(toggleSleepMode),
            keyEquivalent: ""
        )
        sleepModeMenuItem.target = self
        menu.addItem(sleepModeMenuItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: L10n.quitSleep,
            action: #selector(quitApplication),
            keyEquivalent: ""
        )
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    // MARK: - State change

    private func onChange() {
        applyButtonStyle()
        updateMenuItem()
    }

    private func applyButtonStyle() {
        guard let button = statusItem.button else { return }

        let img = SleepIconFactory.image(isSleepBlocked: isSleepBlocked)
        img?.isTemplate = false
        button.image             = img
        button.imageScaling      = .scaleProportionallyDown
        button.imagePosition     = .imageOnly
        button.contentTintColor  = nil
        button.toolTip = isSleepBlocked ? L10n.tooltipBlocked : L10n.tooltipAllowed
    }

    private func updateMenuItem() {
        sleepModeMenuItem.title = menuToggleTitle()
        // The checkmark appears when sleep is ALLOWED (white filled icon).
        // If isSleepBlocked = false, sleep is ALLOWED -> state = .on.
        sleepModeMenuItem.state = isSleepBlocked ? .off : .on
    }

    private func menuToggleTitle() -> String {
        // isSleepBlocked = true  → sleep is BLOCKED  → offer to allow it
        // isSleepBlocked = false → sleep is ALLOWED  → offer to block it
        isSleepBlocked ? L10n.turnOnSleep : L10n.turnOffSleep
    }

    private static let pmsetRegex = try! NSRegularExpression(
        pattern: "(?im)^\\s*(?:disablesleep|SleepDisabled)\\s+([01])\\s*$",
        options: []
    )

    // MARK: - pmset state

    private func readCurrentState() -> Bool {
        let result = Shell.run("/usr/bin/pmset", arguments: ["-g"])
        let output = result.output
        let range = NSRange(location: 0, length: output.utf16.count)

        guard let match = Self.pmsetRegex.firstMatch(in: output, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: output) else {
            return false
        }
        return output[valueRange] == "1"
    }

    // MARK: - Actions

    @objc private func toggleSleepMode() {
        guard !isWorking else { return }
        isWorking = true

        // Disable the menu item while working
        sleepModeMenuItem.isEnabled = false

        let enableBlocking = !isSleepBlocked
        let value = enableBlocking ? "1" : "0"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            // Step 1 — ensure the sudoers entry exists (one-time password prompt)
            guard self.ensureSudoersEntry() else {
                DispatchQueue.main.async {
                    self.isWorking = false
                    self.sleepModeMenuItem.isEnabled = true
                }
                return
            }

            // Step 2 — run pmset via sudo (no password needed from now on)
            let result = Shell.run(
                "/usr/bin/sudo",
                arguments: ["/usr/bin/pmset", "-a", "disablesleep", value]
            )

            DispatchQueue.main.async {
                self.isWorking = false
                self.sleepModeMenuItem.isEnabled = true

                if result.exitCode == 0 {
                    self.isSleepBlocked = enableBlocking
                } else {
                    NSAlert.show(
                        message: L10n.cannotChange,
                        info: result.output.isEmpty ? L10n.checkAdmin : result.output
                    )
                }
            }
        }
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    // MARK: - Sudoers setup (one-time)

    /// Ensures `/etc/sudoers.d/sleepmode-pmset` exists so that the current user
    /// can run `sudo pmset -a disablesleep` without a password.
    ///
    /// If the file is missing the macOS password dialog appears **once**.
    /// Every subsequent call returns `true` immediately without any prompt.
    @discardableResult
    private func ensureSudoersEntry() -> Bool {
        guard !FileManager.default.fileExists(atPath: Self.sudoersPath) else {
            return true
        }

        let username = NSUserName()
        guard username.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            DispatchQueue.main.async {
                NSAlert.show(message: L10n.unsupportedUsername, info: username)
            }
            return false
        }

        let shellScript = buildSudoersScript(for: username)
        let result = Shell.runPrivileged(script: shellScript)

        // -128 = user clicked Cancel — silent
        if result.exitCode == -128 { return false }

        if result.exitCode != 0 {
            DispatchQueue.main.async {
                NSAlert.show(
                    message: L10n.cannotSetupPerms,
                    info: result.output
                )
            }
            return false
        }

        return true
    }

    private func buildSudoersScript(for username: String) -> String {
        let line1 = "# Managed by Sleep."
        let line2 = "# Allows this user to toggle only pmset disablesleep without re-entering a password."
        let line3 = "\(username) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"

        return """
        set -e
        file=/private/etc/sudoers.d/sleepmode-pmset
        tmp=$(/usr/bin/mktemp /private/etc/sudoers.d/sleepmode-pmset.XXXXXX)
        /usr/bin/printf '%s\\n' '\(line1)' > "$tmp"
        /usr/bin/printf '%s\\n' '\(line2)' >> "$tmp"
        /usr/bin/printf '%s\\n' '\(line3)' >> "$tmp"
        /bin/chmod 0440 "$tmp"
        /usr/sbin/visudo -cf "$tmp" > /dev/null
        /bin/mv "$tmp" "$file"
        """
    }

    // MARK: - Launch notification

    /// Shows "Sleep remains available from the menu bar." the very first time
    /// the app launches — same as the original binary.
    private func showLaunchNotificationIfNeeded() {
        let key = "SleepLaunchNotificationShown"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)

        // Small delay so the status item is visible before the alert appears
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSAlert.show(message: "Sleep", info: L10n.launchInfo)
        }
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        // Sync state in case an external tool changed pmset
        let current = readCurrentState()
        if current != isSleepBlocked {
            isSleepBlocked = current
        }
    }
}

// MARK: - NSAlert convenience

private extension NSAlert {
    static func show(message: String, info: String) {
        let alert = NSAlert()
        alert.messageText     = message
        alert.informativeText = info
        alert.alertStyle      = .informational
        alert.runModal()
    }
}
