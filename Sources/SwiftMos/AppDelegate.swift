import AppKit
import SwiftMosCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var model = AppModel()
    private lazy var menuPanel = MenuBarPanel(
        model: model,
        onEditRules: { [weak self] in self?.editRules() },
        onRequestAccessibility: { [weak self] in self?.requestAccessibility() },
        onOpenAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() },
        onQuit: { NSApp.terminate(nil) }
    )
    private lazy var rulesWindow = AppRulesWindow(model: model)
    private var bridge: ToolHubBridge?
    private var statusItem: NSStatusItem?
    private var pendingAccessibilityRequest: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ToolHubBridge.hasEarlierInstance(of: ScrollConfiguration.bundleIdentifier) {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        model.start()
        model.onStatusChange = { [weak self] in self?.publishStatus() }
        let bridge = ToolHubBridge(
            tool: "swiftmos",
            onMergedMode: { [weak self] in self?.setMergedMode($0) },
            onRequestStatus: { [weak self] in
                guard let self else { return }
                // Permission can also be revoked while the polling timer is stopped.
                if model.runtime.hasPermission != ScrollEngine.hasScrollPermission {
                    model.refresh()
                } else {
                    publishStatus()
                }
            },
            onCommand: { [weak self] in self?.handleCommand($0, anchor: $1) }
        )
        self.bridge = bridge
        bridge.start()
        MacUpdater.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard let bridge else { return }
        pendingAccessibilityRequest?.cancel()
        bridge.stop()
        model.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if pendingAccessibilityRequest != nil { sendAccessibilityRequest() }
    }

    private func setMergedMode(_ merged: Bool) {
        menuPanel.close()
        if merged, let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        } else if !merged, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: "SwiftMos")
            item.button?.image?.isTemplate = true
            item.button?.target = self
            item.button?.action = #selector(togglePanel)
            item.button?.setAccessibilityIdentifier("swiftmos.statusItem")
            statusItem = item
            updateStatusItem()
        }
    }

    private func updateStatusItem() {
        statusItem?.button?.toolTip = "SwiftMos · \(model.statusLabel)"
    }

    private func publishStatus() {
        updateStatusItem()
        bridge?.publish(model.toolHubStatus)
    }

    @objc private func togglePanel() {
        if menuPanel.isVisible {
            menuPanel.close()
        } else {
            openPanel(anchor: statusItem?.button?.window?.frame, standalone: true)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if statusItem != nil && !flag { openPanel(anchor: nil, standalone: true) }
        return true
    }

    private func openPanel(anchor: NSRect?, standalone: Bool) {
        model.refresh()
        menuPanel.show(
            anchor: anchor ?? statusItem?.button?.window?.frame ?? fallbackAnchor(),
            onBackToHub: standalone ? nil : { [weak self] in
                self?.menuPanel.close()
                self?.bridge?.returnToHub()
            }
        )
        if standalone && model.permissionAction == .request {
            requestAccessibility(keepPanel: true)
        }
    }

    private func fallbackAnchor() -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        return NSRect(x: mouse.x, y: (screen?.visibleFrame.maxY ?? mouse.y) + 5, width: 1, height: 1)
    }

    private func editRules() {
        menuPanel.close()
        rulesWindow.show()
    }

    private func requestAccessibility(keepPanel: Bool = false, explicitRetry: Bool = false) {
        guard pendingAccessibilityRequest == nil else { return }
        model.refresh()
        guard !model.runtime.hasPermission else { publishStatus(); return }
        guard model.permissionAction == .request || explicitRetry else { return }
        if !keepPanel { menuPanel.close() }
        NSApp.activate()
        if NSApp.isActive {
            sendAccessibilityRequest()
        } else {
            // A menu bar app may stay inactive after closing its last window.
            pendingAccessibilityRequest = Task { [weak self] in
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    self?.sendAccessibilityRequest()
                } catch {
                    return
                }
            }
        }
    }

    private func sendAccessibilityRequest() {
        pendingAccessibilityRequest?.cancel()
        pendingAccessibilityRequest = nil
        model.requestAccessibility()
    }

    private func openAccessibilitySettings() {
        model.refresh()
        guard pendingAccessibilityRequest == nil, model.permissionAction == .settings else { return }
        menuPanel.close()
        // Only reveal the actual bundle on an explicit settings click, never after the async AX prompt.
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        let pane = if #available(macOS 27.3, *) {
            "com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        } else {
            "com.apple.preference.security?Privacy_Accessibility"
        }
        if let url = URL(string: "x-apple.systempreferences:\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func handleCommand(_ action: String, anchor: NSRect?) {
        switch action {
        case "openPanel": openPanel(anchor: anchor, standalone: false)
        case "requestPermission": requestAccessibility(explicitRetry: true)
        case "closePanel": menuPanel.close()
        case "toggleSmooth": model.set(\.smooth, to: !model.config.smooth)
        case "toggleReverse": model.set(\.reverse, to: !model.config.reverse)
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }
}
