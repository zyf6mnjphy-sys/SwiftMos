import AppKit
import SwiftUI

@MainActor
final class MenuBarPanel {
    private static let width: CGFloat = 324
    private let model: AppModel
    private let onEditRules: () -> Void
    private let onRequestAccessibility: () -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onQuit: () -> Void
    private var panel: NSPanel?
    private var hostingView: NSHostingView<Content>?
    private var anchor: NSRect?
    private var mouseMonitor: Any?
    private var keyMonitor: Any?

    init(
        model: AppModel,
        onEditRules: @escaping () -> Void,
        onRequestAccessibility: @escaping () -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.model = model
        self.onEditRules = onEditRules
        self.onRequestAccessibility = onRequestAccessibility
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
        self.onQuit = onQuit
    }

    var isVisible: Bool { panel?.isVisible == true }

    func show(anchor: NSRect, onBackToHub: (() -> Void)?) {
        self.anchor = anchor
        let root = Content(
            menu: MenuBarView(
                model: model,
                onBackToHub: onBackToHub,
                onEditRules: onEditRules,
                onRequestAccessibility: onRequestAccessibility,
                onOpenAccessibilitySettings: onOpenAccessibilitySettings,
                onQuit: onQuit
            ),
            onHeightChange: { [weak self] height in self?.position(height: height) }
        )
        if let panel {
            hostingView?.rootView = root
            position(height: panel.frame.height)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let hosting = NSHostingView(rootView: root)
        hostingView = hosting
        let size = hosting.fittingSize
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 13
        background.layer?.masksToBounds = true
        hosting.frame = background.bounds
        hosting.autoresizingMask = [.width, .height]
        background.addSubview(hosting)

        let window = KeyablePanel(
            contentRect: background.bounds, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        window.title = "SwiftMos"
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.contentView = background
        panel = window
        position(height: size.height)
        window.makeKeyAndOrderFront(nil)

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.close()
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard event.keyCode == 53, window?.isKeyWindow == true else { return event }
            self?.close()
            return nil
        }
    }

    func close() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        mouseMonitor = nil
        keyMonitor = nil
        panel?.orderOut(nil)
        panel = nil
        hostingView = nil
        anchor = nil
    }

    private func position(height: CGFloat) {
        guard let panel, let anchor, height.isFinite, height > 0 else { return }
        let center = NSPoint(x: anchor.midX, y: anchor.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }

        let width = Self.width
        let x = min(max(anchor.midX - width / 2, visible.minX + 5), visible.maxX - width - 5)
        let y = min(anchor.minY - 5, visible.maxY) - height
        let frame = NSRect(x: x, y: y, width: width, height: height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private struct Content: View {
        let menu: MenuBarView
        let onHeightChange: (CGFloat) -> Void

        var body: some View {
            menu
                .frame(width: MenuBarPanel.width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: onHeightChange)
        }
    }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
