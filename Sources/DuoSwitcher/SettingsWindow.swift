import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var clickMonitor: Any?
    var anchorFrame: () -> NSRect? = { nil }
    var onLanguageChange: (AppLanguage) -> Void = { _ in }

    func show() {
        if window == nil {
            let view = SettingsView(settings: .shared, onLanguageChange: { [weak self] in self?.onLanguageChange($0) })
            let hosting = NSHostingController(rootView: view)
            hosting.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: hosting)
            window.title = String(localized: "DuoSwitcher Settings")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(hosting.view.fittingSize)
            self.window = window
        }
        if let window, !window.isVisible { place(window) }
        if clickMonitor == nil {
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                MainActor.assumeIsolated { self?.dropFocusIfNeeded(for: event) }
                return event
            }
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let window = self?.window, !window.isKeyWindow else { return }
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }

    private func place(_ window: NSWindow) {
        guard let anchor = anchorFrame(), anchor.width > 0, anchor.minX > 1,
              let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        if window.frame.height > visible.height - 20 {
            window.setContentSize(NSSize(width: window.contentLayoutRect.width, height: visible.height - 60))
        }
        let size = window.frame.size
        debugLog("settings below the icon: x=\(Int(anchor.midX)), screen \(Int(visible.width))")
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
        window.setFrameTopLeftPoint(NSPoint(x: x, y: visible.maxY - 6))
    }

    private func dropFocusIfNeeded(for event: NSEvent) {
        guard let window, event.window === window else { return }
        let location = event.locationInWindow
        Task { @MainActor in
            guard let responder = window.firstResponder as? NSView, responder is NSTextInputClient else { return }
            let frame = responder.convert(responder.bounds, to: nil).insetBy(dx: -8, dy: -8)
            if !frame.contains(location) { window.makeFirstResponder(nil) }
        }
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

private struct SettingsView: View {
    @Bindable var settings: AppSettings
    let onLanguageChange: (AppLanguage) -> Void

    private static var idealHeight: CGFloat {
        let available = NSScreen.main.map { $0.visibleFrame.height - 60 } ?? 1080
        return max(400, min(1080, available))
    }

    var body: some View {
        Form {
            generalSection
            autoSwitchingSection
            shortcutsSection
            iconSection
            soundSection
            exceptionsSection
        }
        .formStyle(.grouped)
        .appLayoutDirection()
        .scrollBounceBehavior(.basedOnSize)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            settings.refreshLaunchAtLogin()
        }
        .frame(width: 520)
        .frame(minHeight: 400, idealHeight: Self.idealHeight)
    }

    private var generalSection: some View {
        Section {
            Toggle("Launch at login", isOn: Binding(
                get: { settings.launchAtLogin || settings.launchAtLoginNeedsApproval },
                set: { settings.setLaunchAtLogin($0) }
            ))
            if settings.launchAtLoginNeedsApproval {
                HStack(alignment: .firstTextBaseline) {
                    SectionHint("macOS is waiting for your approval: turn DuoSwitcher on in System Settings → General → Login Items.")
                    Button("Open Login Items") { settings.openLoginItemsSettings() }
                        .controlSize(.small)
                }
            }
            MenuSelect(title: "Language",
                       selection: Binding(get: { AppLanguage.current }, set: { onLanguageChange($0) }),
                       options: AppLanguage.allCases,
                       label: \.title)
        } header: {
            SectionTitle("General")
        }
    }

    private var autoSwitchingSection: some View {
        Section {
            Toggle("Auto-switching", isOn: $settings.autoSwitching)
            LabeledContent("Correct the word on") {
                HStack(spacing: 6) {
                    Chip(title: "Tab", isOn: settings.autoTriggers.contains(.tab)) { settings.toggle(.tab) }
                    Chip(title: String(localized: "Space"), isOn: settings.autoTriggers.contains(.space)) { settings.toggle(.space) }
                    Chip(title: "Enter", isOn: settings.autoTriggers.contains(.enter)) { settings.toggle(.enter) }
                }
            }
            .disabled(!settings.autoSwitching)
            Toggle("Don’t correct after a manual layout change", isOn: $settings.skipAfterManualLayoutChange)
                .disabled(!settings.autoSwitching)
            SideRow(title: "Keyboard layouts") {
                HStack(spacing: 4) {
                    ForEach(KeyboardLayout.enabled().filter { settings.isLayoutActive($0.id) }, id: \.id) { layout in
                        LanguageBadge(code: layout.language)
                    }
                }
            } panel: {
                LayoutsPanel(settings: settings)
            }
        } header: {
            SectionTitle("Auto-switching")
        } footer: {
            SectionHint("If you switch the layout yourself, DuoSwitcher leaves the next word as it is.")
        }
    }

    private var iconSection: some View {
        Section {
            HStack(spacing: 16) {
                IconOption(title: "Flag",
                           image: FlagRenderer.wavingFlag(.unitedStatesAndKingdom, size: NSSize(width: 54, height: 42)),
                           isSelected: settings.iconStyle == .flag) { settings.iconStyle = .flag }
                IconOption(title: "Language code",
                           image: FlagRenderer.textIcon("en", size: NSSize(width: 52, height: 32)),
                           isSelected: settings.iconStyle == .code) { settings.iconStyle = .code }
                Spacer()
            }
            .padding(.vertical, 4)
        } header: {
            SectionTitle("Menu bar icon")
        }
    }

    private var soundSection: some View {
        Section {
            Toggle("Play a sound on correction", isOn: $settings.playsSound)
            MenuSelect(title: "Sound",
                       selection: $settings.soundName,
                       options: AppSettings.systemSounds,
                       label: { $0 })
            .disabled(!settings.playsSound)
            .onChange(of: settings.soundName) { settings.playSound() }
            HStack {
                Text("Volume")
                Slider(value: $settings.soundVolume, in: 0.05...1) { editing in
                    if !editing { settings.playSound() }
                }
                Button {
                    settings.playSound()
                } label: {
                    Image(systemName: "music.note")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .help(String(localized: "Listen"))
            }
            .disabled(!settings.playsSound)
        } header: {
            SectionTitle("Sound")
        }
    }

    private var shortcutsSection: some View {
        Section {
            TriggerPicker(title: "Last word", trigger: $settings.lastWordTrigger)
            TriggerPicker(title: "Selected text", trigger: $settings.selectionTrigger)
        } header: {
            SectionTitle("Shortcuts")
        } footer: {
            SectionHint("Last word — undo or fix the word you just typed. Selected text — convert it to the other layout. ⇧⇧ ⌃⌃ ⌥⌥ ⌘⌘ — press the key twice quickly. “Custom…” — any shortcut with ⌘, ⌃ or ⌥, for example ⌃⇧Space.")
        }
    }

    private var exceptionsSection: some View {
        Section {
            SideRow(title: "Word exceptions") {
                Text("\(settings.ignoredWords.count) words").foregroundStyle(.secondary)
            } panel: {
                WordsPanel(settings: settings)
            }
            SideRow(title: "App exceptions") {
                Text("\(settings.excludedApps.count) apps").foregroundStyle(.secondary)
            } panel: {
                AppsPanel(settings: settings)
            }
        } header: {
            SectionTitle("Exceptions")
        }
    }
}

private struct SideRow<Value: View, Panel: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let value: () -> Value
    @ViewBuilder let panel: () -> Panel

    @State private var isShown = false

    var body: some View {
        Button {
            isShown.toggle()
        } label: {
            HStack {
                Text(title)
                Spacer()
                value()
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isShown, arrowEdge: .trailing) {
            panel()
                .appLayoutDirection()
                .padding(16)
                .frame(width: 330)
        }
    }
}

private struct LanguageBadge: View {
    let code: String

    var body: some View {
        Text(verbatim: code.prefix(2).uppercased())
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.75), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

private struct LayoutsPanel: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Keyboard layouts").font(.headline)
            ForEach(KeyboardLayout.enabled(), id: \.id) { layout in
                HStack(spacing: 10) {
                    Image(nsImage: flagImage(for: layout))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: layout.name)
                        if !WordChecker.hasDictionary(layout.language) {
                            Text("Manual correction only — macOS has no dictionary for this language")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.isLayoutActive(layout.id) },
                        set: { settings.setLayout(layout.id, active: $0) }
                    ))
                    .labelsHidden()
                }
            }
            Divider()
            Button("Open Keyboard Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
            SectionHint("DuoSwitcher switches between the layouts turned on here. Add new layouts in System Settings → Keyboard → Input Sources.")
        }
    }

    private func flagImage(for layout: KeyboardLayout) -> NSImage {
        if let kind = FlagKind(language: layout.language) { return FlagRenderer.wavingFlag(kind) }
        return FlagRenderer.textIcon(layout.language)
    }
}

private struct WordsPanel: View {
    @Bindable var settings: AppSettings

    @State private var newWord = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Word exceptions").font(.headline)
            if settings.ignoredWords.isEmpty {
                Text("No words yet").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(settings.ignoredWords, id: \.self) { word in
                            HStack {
                                Text(verbatim: word)
                                Spacer()
                                RemoveButton { settings.removeIgnoredWord(word) }
                            }
                            .padding(.vertical, 5)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 240)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                TextField("", text: $newWord, prompt: Text("Add a word"))
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .focused($fieldFocused)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(fieldFocused ? Color.accentColor : Color.primary.opacity(0.15),
                                          lineWidth: fieldFocused ? 2 : 1)
                    )
                    .onSubmit(addWord)
                Button("Add", action: addWord)
                    .controlSize(.large)
                    .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            SectionHint("A word is added here automatically after you undo its correction \(Switcher.undosBeforeIgnore) times.")
        }
    }

    private func addWord() {
        settings.addIgnoredWord(newWord)
        newWord = ""
    }
}

private struct AppsPanel: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("App exceptions").font(.headline)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(settings.excludedApps, id: \.self) { bundleID in
                        HStack {
                            AppLabel(bundleID: bundleID)
                            Spacer()
                            RemoveButton { settings.removeExcludedApp(bundleID) }
                        }
                        .padding(.vertical, 5)
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 280)
            .fixedSize(horizontal: false, vertical: true)
            Button("Add App…", action: chooseApp)
            SectionHint("No auto-switching in these apps. Shortcuts still work.")
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Add")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let bundleID = Bundle(url: url)?.bundleIdentifier { settings.addExcludedApp(bundleID: bundleID) }
        }
    }
}

private struct IconOption: View {
    let title: LocalizedStringKey
    let image: NSImage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(nsImage: image)
                    .frame(width: 72, height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.1),
                                          lineWidth: isSelected ? 2 : 1)
                    )
                Text(title)
                    .font(.callout)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct SectionTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.primary)
    }
}

private struct SectionHint: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "info.circle")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

private struct AppLabel: View {
    let bundleID: String

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 20, height: 20)
            Text(verbatim: name)
            if url == nil, !bundleID.hasSuffix(".") {
                Text("not installed")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var url: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    private var name: String {
        if bundleID == "com.jetbrains." { return String(localized: "JetBrains IDEs") }
        guard let url else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private var icon: NSImage {
        if let url { return NSWorkspace.shared.icon(forFile: url.path) }
        return NSWorkspace.shared.icon(for: .application)
    }
}

private struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.red.opacity(0.8))
        }
        .buttonStyle(.borderless)
        .help(String(localized: "Remove"))
    }
}

private struct MenuSelect<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        LabeledContent(title) {
            PopUpMenuButton(
                title: label(selection),
                entries: options.map { option in
                    .item(label(option), checked: option == selection) { selection = option }
                }
            )
        }
    }
}

private struct TriggerPicker: View {
    let title: LocalizedStringKey
    @Binding var trigger: Trigger

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                ForEach(ModifierTap.allCases) { tap in
                    Chip(title: tap.symbol, isOn: trigger == .doubleTap(tap)) {
                        trigger = trigger == .doubleTap(tap) ? .off : .doubleTap(tap)
                    }
                    .help(Trigger.doubleTap(tap).title)
                }
                if isRecording {
                    Chip(title: String(localized: "Press a shortcut…"), isOn: true, isRecording: true, action: stopRecording)
                } else if case .combo = trigger {
                    Chip(title: trigger.title, isOn: true, action: startRecording)
                        .help(String(localized: "Record Shortcut…"))
                } else {
                    Chip(title: String(localized: "Custom…"), isOn: false, action: startRecording)
                }
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape {
            stopRecording()
            return
        }
        let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
        guard Trigger.isAllowedCombo(keyCode: event.keyCode, flags: flags) else {
            NSSound.beep()
            return
        }
        trigger = Trigger(keyCode: event.keyCode, flags: flags)
        stopRecording()
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }
}

private struct Chip: View {
    let title: String
    let isOn: Bool
    var isRecording = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(minWidth: 30, minHeight: 26)
                .foregroundStyle(isOn && !isRecording ? Color.white : isRecording ? Color.accentColor : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOn && !isRecording ? Color.accentColor : Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isRecording ? Color.accentColor : .clear, lineWidth: 1.5)
                )
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private extension ModifierTap {
    var symbol: String {
        switch self {
        case .shift: "⇧⇧"
        case .control: "⌃⌃"
        case .option: "⌥⌥"
        case .command: "⌘⌘"
        }
    }
}

private enum MenuEntry {
    case item(String, checked: Bool, action: () -> Void)
    case separator
}

private struct PopUpMenuButton: NSViewRepresentable {
    let title: String
    let entries: [MenuEntry]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: title, target: context.coordinator, action: #selector(Coordinator.open(_:)))
        button.bezelStyle = .push
        button.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
        button.userInterfaceLayoutDirection = .app
        button.imagePosition = .imageTrailing
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        button.title = title
        button.isEnabled = context.environment.isEnabled
        context.coordinator.entries = entries
    }

    @MainActor
    final class Coordinator: NSObject {
        var entries: [MenuEntry] = []
        private var actions: [() -> Void] = []

        @objc func open(_ sender: NSButton) {
            let menu = NSMenu()
            menu.autoenablesItems = false
            actions = []
            for entry in entries {
                switch entry {
                case .separator:
                    menu.addItem(.separator())
                case .item(let title, let checked, let action):
                    let item = NSMenuItem(title: title, action: #selector(pick(_:)), keyEquivalent: "")
                    item.target = self
                    item.tag = actions.count
                    item.state = checked ? .on : .off
                    actions.append(action)
                    menu.addItem(item)
                }
            }
            let width = max(menu.size.width, sender.bounds.width)
            let y = sender.isFlipped ? sender.bounds.maxY + 4 : -4
            menu.userInterfaceLayoutDirection = .app
            let x = AppLanguage.isRightToLeft ? sender.bounds.minX : sender.bounds.maxX - width
            menu.popUp(positioning: nil, at: NSPoint(x: x, y: y), in: sender)
        }

        @objc private func pick(_ item: NSMenuItem) {
            guard actions.indices.contains(item.tag) else { return }
            actions[item.tag]()
        }
    }
}
