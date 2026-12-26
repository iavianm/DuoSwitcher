import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let settings = AppSettings.shared
    private let switcher = Switcher()
    private let permissions = Permissions()
    private let permissionWindow = PermissionWindow()
    private let settingsWindow = SettingsWindow()
    private let toast = Toast()

    private var shownIconKey = ""
    private var autoSwitchingItem: NSMenuItem?
    private var soundItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: 34)
        item.menu = makeMenu()
        statusItem = item
        updateStatusIcon()
        observeIconSettings()
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutMayHaveChanged() }
        }
        Task { @MainActor [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(1))
                self?.updateStatusIcon()
            }
        }

        toast.anchorFrame = { [weak self] in self?.statusItem?.button?.window?.frame }
        settingsWindow.anchorFrame = { [weak self] in self?.statusItem?.button?.window?.frame }
        switcher.onWordIgnored = { [weak self] word, replacement in
            self?.toast.show(
                title: String(localized: "Added to exceptions"),
                message: String(localized: "You undid this correction \(Switcher.undosBeforeIgnore) times — DuoSwitcher won’t change this word anymore."),
                change: (from: word, to: replacement),
                actionTitle: String(localized: "Keep correcting it"),
                action: { self?.settings.removeIgnoredWord(word) }
            )
        }

        settingsWindow.onLanguageChange = { [weak self] language in
            guard language != AppLanguage.current else { return }
            language.apply()
            self?.relaunch(arguments: ["--open-settings"])
        }

        startSwitcher()
        if settings.launchAtLogin { settings.setLaunchAtLogin(true) }

        if CommandLine.arguments.contains("--open-settings") {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                self.settingsWindow.show()
            }
        }
    }

    private func layoutMayHaveChanged() {
        updateStatusIcon()
        Task { @MainActor [weak self] in
            for delay in [150, 500] {
                try? await Task.sleep(for: .milliseconds(delay))
                self?.updateStatusIcon()
            }
        }
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let iconKey = "\(settings.iconStyle.rawValue)|\(KeyboardLayout.current()?.id ?? "?")"
        guard iconKey != shownIconKey else { return }
        shownIconKey = iconKey
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        let layout = KeyboardLayout.current()
        let language = layout?.language ?? "?"
        button.toolTip = layout.map { "DuoSwitcher — \($0.id.components(separatedBy: ".").last ?? $0.id)" }

        switch settings.iconStyle {
        case .flag:
            if let kind = settings.flagKind(forLanguage: language) {
                button.image = FlagRenderer.wavingFlag(kind)
            } else {
                button.image = FlagRenderer.textIcon(language)
            }
        case .code:
            button.image = FlagRenderer.textIcon(language)
        }
    }

    private func observeIconSettings() {
        withObservationTracking {
            _ = settings.iconStyle
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateStatusIcon()
                self?.observeIconSettings()
            }
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.userInterfaceLayoutDirection = .app

        let autoSwitching = NSMenuItem(title: String(localized: "Auto-switching"),
                                       action: #selector(toggleAutoSwitching), keyEquivalent: "")
        autoSwitching.target = self
        menu.addItem(autoSwitching)
        autoSwitchingItem = autoSwitching

        let sound = NSMenuItem(title: String(localized: "Sound on correction"),
                               action: #selector(toggleSound), keyEquivalent: "")
        sound.target = self
        menu.addItem(sound)
        soundItem = sound

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: String(localized: "Settings…"),
                                      action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(title: String(localized: "About DuoSwitcher"),
                                   action: #selector(openAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit DuoSwitcher"),
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        autoSwitchingItem?.state = settings.autoSwitching ? .on : .off
        soundItem?.state = settings.playsSound ? .on : .off
    }

    @objc private func toggleAutoSwitching() {
        settings.autoSwitching.toggle()
    }

    @objc private func toggleSound() {
        settings.playsSound.toggle()
    }

    @objc private func openAbout() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let credits = NSAttributedString(
                string: String(localized: "Just type. DuoSwitcher takes care of the layout."),
                attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium),
                             .foregroundColor: NSColor.labelColor,
                             .paragraphStyle: paragraph]
            )
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
            for window in NSApp.windows where window.isVisible && window !== self.statusItem?.button?.window {
                if String(describing: type(of: window)).contains("About") || window.title.isEmpty {
                    window.level = .floating
                    window.orderFrontRegardless()
                }
            }
        }
    }

    @objc private func openSettings() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            self.permissions.refresh()
            if self.permissions.allGranted {
                self.settingsWindow.show()
            } else {
                self.permissionWindow.show(permissions: self.permissions)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    private func startSwitcher() {
        permissions.refresh()
        debugLog("permissions: inputMonitoring=\(permissions.inputMonitoring) accessibility=\(permissions.accessibility)")

        guard permissions.allGranted else {
            permissionWindow.show(permissions: permissions)
            Task { @MainActor in
                let startedWithAccessibility = self.permissions.accessibility
                while !self.permissions.allGranted {
                    try? await Task.sleep(for: .seconds(1))
                    self.permissions.refresh()
                    if self.permissions.accessibility, !startedWithAccessibility { break }
                }
                self.permissionWindow.close()
                self.relaunch()
            }
            return
        }

        if switcher.start() {
            debugLog("switcher started")
            watchPermissions()
        } else {
            debugLog("failed to connect to the keyboard")
        }
    }

    private func watchPermissions() {
        let startedAt = Date()
        Task { @MainActor in
            while await self.isTapHealthy() {
                try? await Task.sleep(for: .seconds(1))
            }
            debugLog("event tap disabled by the system")
            self.switcher.stop()
            let uptime = Date().timeIntervalSince(startedAt)
            if uptime < 10 { try? await Task.sleep(for: .seconds(10 - uptime)) }
            while true {
                self.relaunch()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func isTapHealthy() async -> Bool {
        for _ in 0..<3 {
            if switcher.isRunning { return true }
            switcher.resume()
            try? await Task.sleep(for: .milliseconds(400))
        }
        return switcher.isRunning
    }

    private func relaunch(arguments: [String] = []) {
        debugLog("relaunching")
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.arguments = arguments
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { app, _ in
            guard app != nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}

func debugLog(_ message: String) {
    #if DEBUG
    let line = Data("\(Date().formatted(date: .omitted, time: .standard)) \(message)\n".utf8)
    FileHandle.standardError.write(line)

    let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/DuoSwitcher.log")
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile()
        handle.write(line)
        try? handle.close()
    } else {
        try? line.write(to: url)
    }
    #endif
}
