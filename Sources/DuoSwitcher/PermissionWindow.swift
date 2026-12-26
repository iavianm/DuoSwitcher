import AppKit
import SwiftUI

@MainActor
@Observable
final class Permissions {
    private(set) var inputMonitoring = false
    private(set) var accessibility = false

    var allGranted: Bool { inputMonitoring && accessibility }

    init() { refresh() }

    func refresh() {
        let hasAccessibility = AXIsProcessTrusted() && CGPreflightPostEventAccess()
        let hasInputMonitoring = CGPreflightListenEventAccess()
        if accessibility != hasAccessibility { accessibility = hasAccessibility }
        if inputMonitoring != hasInputMonitoring { inputMonitoring = hasInputMonitoring }
    }

    func requestInputMonitoring() {
        CGRequestListenEventAccess()
        Self.openSettings(pane: "Privacy_ListenEvent")
    }

    func requestAccessibility() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        Self.openSettings(pane: "Privacy_Accessibility")
    }

    private static func openSettings(pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

@MainActor
final class PermissionWindow {
    private var window: NSWindow?

    func show(permissions: Permissions) {
        if window == nil {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.title = "DuoSwitcher"
            window.contentView = NSHostingView(rootView: PermissionView(permissions: permissions))
            window.isReleasedWhenClosed = false
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace]
            window.setContentSize(window.contentView?.fittingSize ?? NSSize(width: 460, height: 400))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    func close() {
        window?.close()
        window = nil
    }
}

private struct PermissionView: View {
    let permissions: Permissions

    private var needsOnlyInputMonitoring: Bool {
        permissions.accessibility && !permissions.inputMonitoring
    }

    private var mustAddManually: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("DuoSwitcher needs your permission")
                .font(.title2.bold())

            Text("To fix words typed in the wrong keyboard layout, the app needs to see your keystrokes and type the corrected text.")
                .fixedSize(horizontal: false, vertical: true)

            if needsOnlyInputMonitoring {
                PermissionStep(number: 1, title: "Input Monitoring", detail: "To see which keys you press.") {
                    Button("Open Settings", action: permissions.requestInputMonitoring)
                }
            } else {
                PermissionStep(number: 1, title: "Open the permission list", detail: listName) {
                    Button("Open Settings", action: permissions.requestAccessibility)
                        .buttonStyle(.borderedProminent)
                }
                if mustAddManually {
                    PermissionStep(number: 2, title: "Click “+” and choose DuoSwitcher",
                                   detail: "The “+” is below the list. DuoSwitcher is in the Applications folder.") {
                        AppIconWithPlus()
                    }
                } else {
                    PermissionStep(number: 2, title: "Turn on DuoSwitcher in the list",
                                   detail: "If DuoSwitcher isn’t in the list, drag this icon there.") {
                        DraggableAppIcon(size: 56)
                    }
                }
                if mustAddManually {
                    PermissionStep(number: 3, title: "Choose “\(Self.systemName("Override System Protections"))”",
                                   detail: "Not the blue button: with it DuoSwitcher won’t work. The warning looks alarming, but macOS says the same about any app with this access.") {
                        EmptyView()
                    }
                } else {
                    PermissionStep(number: 3, title: "Confirm the macOS warning",
                                   detail: "It looks alarming, but macOS says the same about any app with this access.") {
                        EmptyView()
                    }
                }
            }

            Text("This window closes by itself once access is granted. Nothing you type is sent anywhere. Only exceptions and words whose correction you undid are saved, and only on this Mac.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 480)
        .appLayoutDirection()
    }

    private static func systemName(_ name: String) -> String {
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        let preferred = global?["AppleLanguages"] as? [String] ?? []
        let code = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferred).first ?? "en"
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) else { return name }
        return bundle.localizedString(forKey: name, value: name, table: nil)
    }

    private var listName: LocalizedStringKey {
        mustAddManually
            ? "It is called “\(Self.systemName("System & App Protection Override"))”."
            : "It is called “\(Self.systemName("Accessibility"))”."
    }
}

private struct AppIconWithPlus: View {
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: 64, height: 64)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color.accentColor)
                    .offset(x: 4, y: 4)
            }
            .accessibilityHidden(true)
    }
}

private struct DraggableAppIcon: View {
    let size: CGFloat

    var body: some View {
        AppIconDragSource()
            .frame(width: size, height: size)
            .help(String(localized: "Drag into the list in System Settings"))
    }
}

struct AppIconDragSource: NSViewRepresentable {
    func makeNSView(context: Context) -> AppIconDragView { AppIconDragView() }
    func updateNSView(_ view: AppIconDragView, context: Context) {}
}

final class AppIconDragView: NSView, NSDraggingSource {
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSApp.applicationIconImage.draw(in: bounds)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(bounds, contents: NSApp.applicationIconImage)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .link, .generic]
    }
}

private struct PermissionStep<Accessory: View>: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "\(number).circle.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            accessory()
                .fixedSize()
        }
    }
}
