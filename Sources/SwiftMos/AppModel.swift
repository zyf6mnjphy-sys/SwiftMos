import AppKit
import Combine
import SwiftMosCore

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var config: ScrollConfiguration
    @Published private(set) var runtime = ScrollRuntime()
    private static let requestKey = "accessibilityPromptAttempted"
    @Published private var permissionRequested = UserDefaults.standard.bool(forKey: AppModel.requestKey)
    @Published private(set) var launchAtLogin: Bool
    @Published private(set) var message: String?

    private let store = ConfigurationStore()
    private let launchAgent = LaunchAgent()
    private let engine: ScrollEngine
    var onStatusChange: (() -> Void)?

    init() {
        let config = store.load()
        self.config = config
        launchAtLogin = launchAgent.isEnabled
        engine = ScrollEngine(config: config)
        engine.onRuntimeChange = { [weak self] runtime in
            self?.runtime = runtime
            self?.onStatusChange?()
        }
    }

    var statusLabel: String {
        if !runtime.hasPermission { return "需辅助功能" }
        return runtime.tapActive ? "运行中" : "已暂停"
    }

    var toolHubStatus: [String: Any] {
        [
            "smooth": config.smooth,
            "reverse": config.reverse,
            "hasPermission": runtime.hasPermission,
            "tapActive": runtime.tapActive,
            "step": config.step,
            "duration": config.duration,
            "legacyConflict": runtime.legacyConflict,
        ]
    }

    func start() { engine.start() }
    func stop() { engine.stop() }
    func refresh() {
        launchAtLogin = launchAgent.isEnabled
        engine.refresh()
    }
    var permissionAction: ScrollRuntime.PermissionAction {
        runtime.permissionAction(alreadyRequested: permissionRequested)
    }

    func requestAccessibility() {
        refresh()
        // A new explicit ToolHub action can retry. Only the first standalone opening asks automatically.
        guard !runtime.hasPermission else { return }
        permissionRequested = true
        UserDefaults.standard.set(true, forKey: Self.requestKey)
        engine.requestAccessibility()
    }

    func quitLegacyMos() {
        for app in LegacyMos.running {
            if !app.terminate() && !app.isTerminated {
                message = "无法退出原版 Mos。"
            }
        }
        refresh()
    }

    func dismissMessage() { message = nil }

    func set<Value>(_ keyPath: WritableKeyPath<ScrollConfiguration, Value>, to value: Value) {
        var updated = config
        updated[keyPath: keyPath] = value
        apply(updated)
    }

    func resetDefaults() {
        apply(ScrollConfiguration())
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAgent.setEnabled(enabled)
            launchAtLogin = launchAgent.isEnabled
            message = nil
        } catch {
            message = "无法更新开机自启。"
        }
    }

    private func apply(_ updated: ScrollConfiguration) {
        guard config != updated else { return }
        config = updated
        store.save(updated)
        engine.update(updated)
        onStatusChange?()
    }
}
