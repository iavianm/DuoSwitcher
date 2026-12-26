import AppKit
import SwiftUI

@MainActor
final class Toast {
    var anchorFrame: () -> NSRect? = { nil }

    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    private var clock = ToastState()

    func show(title: String, message: String, change: (from: String, to: String)? = nil,
              actionTitle: String? = nil, action: (() -> Void)? = nil,
              duration: TimeInterval = 10) {
        close(animated: false)

        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let clock = ToastState()
        clock.restart(duration: duration)
        self.clock = clock

        let view = ToastView(
            title: title,
            message: message,
            change: change,
            actionTitle: actionTitle,
            clock: clock,
            onAction: { [weak self] in action?(); self?.close(animated: true) },
            onClose: { [weak self] in self?.close(animated: true) },
            onHover: { [weak self] inside in self?.hover(inside) }
        )
        let hosting = FirstClickHostingView(rootView: view)
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        panel.setFrameTopLeftPoint(topLeftPoint(for: panel.frame.size))
        panel.orderFrontRegardless()

        self.panel = panel
        scheduleHide(after: duration)
    }

    func close(animated: Bool) {
        hideTask?.cancel()
        guard let panel else { return }
        self.panel = nil
        guard animated else { panel.orderOut(nil); return }
        Task { @MainActor in
            await NSAnimationContext.runAnimationGroup { $0.duration = 0.25; panel.animator().alphaValue = 0 }
            panel.orderOut(nil)
        }
    }

    private func hover(_ inside: Bool) {
        if inside {
            hideTask?.cancel()
            clock.pause()
        } else {
            clock.restart(duration: 3)
            scheduleHide(after: 3)
        }
    }

    private func scheduleHide(after delay: TimeInterval) {
        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.close(animated: true)
        }
    }

    private func topLeftPoint(for size: NSSize) -> NSPoint {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        if let anchor = anchorFrame(), anchor.width > 0 {
            let x = min(max(anchor.midX - size.width / 2, screen.minX + 4), screen.maxX - size.width - 4)
            return NSPoint(x: x, y: anchor.minY)
        }
        return NSPoint(x: screen.maxX - size.width - 4, y: screen.maxY)
    }
}

@MainActor
@Observable
final class ToastState {
    private(set) var startedAt = Date()
    private(set) var duration: TimeInterval = 10
    private(set) var isPaused = false
    var appeared = false
    var hovering = false

    func restart(duration: TimeInterval) {
        startedAt = Date()
        self.duration = duration
        isPaused = false
    }

    func pause() {
        isPaused = true
    }

    func remaining(at date: Date) -> Double {
        guard !isPaused else { return 1 }
        return max(0, 1 - date.timeIntervalSince(startedAt) / duration)
    }
}

private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct ToastView: View {
    let title: String
    let message: String
    let change: (from: String, to: String)?
    let actionTitle: String?
    let clock: ToastState
    let onAction: () -> Void
    let onClose: () -> Void
    let onHover: (Bool) -> Void

    private let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppBadge()
                VStack(alignment: .leading, spacing: 2) {
                    Text("DuoSwitcher")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(title)
                        .font(.headline)
                }
            }

            if let change {
                ChangeView(from: change.from, to: change.to)
            }

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle {
                HStack {
                    Spacer()
                    Button(actionTitle, action: onAction)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                        .tint(.orange)
                }
            }
        }
        .padding(18)
        .padding(.bottom, 4)
        .frame(width: 340, alignment: .leading)
        .overlay(alignment: .bottom) { CountdownBar(clock: clock).padding(.horizontal, 18).padding(.bottom, 8) }
        .toastBackground(shape)
        .overlay(alignment: .topLeading) {
            if clock.hovering {
                CloseButton(action: onClose)
                    .offset(x: -7, y: -7)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 30, trailing: 14))
        .scaleEffect(clock.appeared ? 1 : 0.85, anchor: .top)
        .offset(y: clock.appeared ? 0 : -14)
        .opacity(clock.appeared ? 1 : 0)
        .appLayoutDirection()
        .onAppear {
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) { clock.appeared = true }
        }
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.15)) { clock.hovering = inside }
            onHover(inside)
        }
    }
}

private struct AppBadge: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 38, height: 38)
            .overlay {
                Image(systemName: "character.cursor.ibeam")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .shadow(color: .orange.opacity(0.35), radius: 4, y: 2)
    }
}

private struct ChangeView: View {
    let from: String
    let to: String

    var body: some View {
        HStack(spacing: 10) {
            WordChip(text: from, isCancelled: false)
            Image(systemName: "arrow.forward")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
            WordChip(text: to, isCancelled: true)
        }
    }
}

private struct WordChip: View {
    let text: String
    let isCancelled: Bool

    var body: some View {
        Text(text)
            .font(.system(.body, design: .rounded).weight(.semibold))
            .strikethrough(isCancelled, color: .red.opacity(0.8))
            .foregroundStyle(isCancelled ? .secondary : .primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.primary.opacity(isCancelled ? 0.05 : 0.1), in: Capsule())
    }
}

private struct CountdownBar: View {
    let clock: ToastState

    var body: some View {
        TimelineView(.animation(paused: clock.isPaused)) { context in
            GeometryReader { geometry in
                Capsule()
                    .fill(.orange.opacity(0.7))
                    .frame(width: geometry.size.width * clock.remaining(at: context.date))
            }
        }
        .frame(height: 3)
        .background(.primary.opacity(0.08), in: Capsule())
    }
}

private struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help(String(localized: "Close"))
    }
}

private extension View {
    @ViewBuilder
    func toastBackground(_ shape: RoundedRectangle) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.1)))
        }
    }
}
