import AppKit
import Observation
import ServiceManagement

enum AutoTrigger: String, CaseIterable, Identifiable {
    case tab, space, enter
    var id: String { rawValue }
}

enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    case flag, code
    var id: String { rawValue }

    init(stored: String?) {
        self = stored == "text" || stored == "code" ? .code : .flag
    }
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    static let defaultExcludedApps = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "com.jetbrains.", "com.microsoft.VSCode", "dev.zed.Zed", "com.apple.dt.Xcode",
    ]

    @ObservationIgnored let defaults: UserDefaults

    var autoSwitching: Bool {
        didSet { defaults.set(autoSwitching, forKey: "autoSwitching") }
    }

    var autoTriggers: Set<AutoTrigger> {
        didSet { defaults.set(autoTriggers.map(\.rawValue), forKey: "autoTriggers") }
    }

    var skipAfterManualLayoutChange: Bool {
        didSet { defaults.set(skipAfterManualLayoutChange, forKey: "skipAfterManualLayoutChange") }
    }

    var disabledLayouts: [String] {
        didSet { defaults.set(disabledLayouts, forKey: "disabledLayouts") }
    }

    var playsSound: Bool {
        didSet { defaults.set(playsSound, forKey: "playsSound") }
    }

    var soundName: String {
        didSet { defaults.set(soundName, forKey: "soundName") }
    }

    var soundVolume: Double {
        didSet { defaults.set(soundVolume, forKey: "soundVolume") }
    }

    var lastWordTrigger: Trigger {
        didSet {
            defaults.set(lastWordTrigger.stored, forKey: "lastWordGesture")
            if lastWordTrigger != .off, lastWordTrigger == selectionTrigger { selectionTrigger = .off }
        }
    }

    var selectionTrigger: Trigger {
        didSet {
            defaults.set(selectionTrigger.stored, forKey: "selectionGesture")
            if selectionTrigger != .off, selectionTrigger == lastWordTrigger { lastWordTrigger = .off }
        }
    }

    var iconStyle: MenuBarIconStyle {
        didSet { defaults.set(iconStyle.rawValue, forKey: "iconStyle") }
    }

    var ignoredWords: [String] {
        didSet { defaults.set(ignoredWords, forKey: "ignoredWords") }
    }

    var excludedApps: [String] {
        didSet { defaults.set(excludedApps, forKey: "excludedApps") }
    }

    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var launchAtLoginNeedsApproval = SMAppService.mainApp.status == .requiresApproval

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        autoSwitching = defaults.object(forKey: "autoSwitching") as? Bool ?? true
        autoTriggers = Set((defaults.stringArray(forKey: "autoTriggers") ?? ["space", "enter"])
            .compactMap(AutoTrigger.init(rawValue:)))
        skipAfterManualLayoutChange = defaults.object(forKey: "skipAfterManualLayoutChange") as? Bool ?? true
        disabledLayouts = defaults.stringArray(forKey: "disabledLayouts") ?? []
        playsSound = defaults.object(forKey: "playsSound") as? Bool ?? true
        soundName = defaults.string(forKey: "soundName") ?? "Pop"
        soundVolume = defaults.object(forKey: "soundVolume") as? Double ?? 0.4
        lastWordTrigger = Trigger(stored: defaults.string(forKey: "lastWordGesture"), fallback: .doubleTap(.shift))
        selectionTrigger = Trigger(stored: defaults.string(forKey: "selectionGesture"), fallback: .doubleTap(.option))
        iconStyle = MenuBarIconStyle(stored: defaults.string(forKey: "iconStyle"))
        ignoredWords = (defaults.stringArray(forKey: "ignoredWords") ?? []).sorted()
        excludedApps = defaults.stringArray(forKey: "excludedApps") ?? Self.defaultExcludedApps
    }

    func flagKind(forLanguage language: String) -> FlagKind? {
        FlagKind(language: language)
    }

    func isLayoutActive(_ id: String) -> Bool {
        !disabledLayouts.contains(id)
    }

    func setLayout(_ id: String, active: Bool) {
        disabledLayouts.removeAll { $0 == id }
        if !active { disabledLayouts.append(id) }
    }

    func toggle(_ trigger: AutoTrigger) {
        if autoTriggers.contains(trigger) { autoTriggers.remove(trigger) } else { autoTriggers.insert(trigger) }
    }

    func isIgnored(_ word: String) -> Bool {
        ignoredWords.contains(word.lowercased())
    }

    func addIgnoredWord(_ word: String) {
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty, !ignoredWords.contains(key) else { return }
        ignoredWords = (ignoredWords + [key]).sorted()
    }

    func removeIgnoredWord(_ word: String) {
        ignoredWords.removeAll { $0 == word.lowercased() }
    }

    func isExcluded(bundleID: String) -> Bool {
        excludedApps.contains { bundleID == $0 || ($0.hasSuffix(".") && bundleID.hasPrefix($0)) }
    }

    func addExcludedApp(bundleID: String) {
        guard !excludedApps.contains(bundleID) else { return }
        excludedApps.append(bundleID)
    }

    func removeExcludedApp(_ bundleID: String) {
        excludedApps.removeAll { $0 == bundleID }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            debugLog("launch at login: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }

    func refreshLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        launchAtLoginNeedsApproval = status == .requiresApproval
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func playSound() {
        guard let sound = NSSound(named: soundName) else { return }
        sound.stop()
        sound.volume = Float(soundVolume)
        sound.play()
    }

    static let systemSounds: [String] = {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: URL(filePath: "/System/Library/Sounds"), includingPropertiesForKeys: nil)) ?? []
        return urls.map { $0.deletingPathExtension().lastPathComponent }.sorted()
    }()
}
