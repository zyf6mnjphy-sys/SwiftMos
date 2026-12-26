import AppKit
import SwiftMosCore

@main
@MainActor
struct SwiftMosMain {
    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--permission-status"]) {
            print(ScrollEngine.hasScrollPermission ? "granted" : "missing")
            return
        }
        if CommandLine.arguments.contains("--status") {
            do {
                try printStatus()
            } catch {
                FileHandle.standardError.write(Data("SwiftMos: \(error.localizedDescription)\n".utf8))
                exit(EXIT_FAILURE)
            }
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func printStatus() throws {
        let live = RunningStatusReader().read()
        let status = CLIStatus(
            config: ConfigurationStore().load(),
            hasPermission: live?.hasPermission ?? ScrollEngine.hasScrollPermission,
            tapActive: live?.tapActive ?? false,
            legacyConflict: live?.legacyConflict ?? !LegacyMos.running.isEmpty,
            launchAtLogin: LaunchAgent().isEnabled
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(status)
        FileHandle.standardOutput.write(json)
        FileHandle.standardOutput.write(Data("\n".utf8))
    }
}

@MainActor
private final class RunningStatusReader: NSObject {
    typealias Status = (hasPermission: Bool, tapActive: Bool, legacyConflict: Bool)
    private var status: Status?

    func read() -> Status? {
        let pid = ProcessInfo.processInfo.processIdentifier
        guard NSRunningApplication.runningApplications(withBundleIdentifier: ScrollConfiguration.bundleIdentifier)
            .contains(where: { !$0.isTerminated && $0.processIdentifier != pid }) else { return nil }

        // TCC can attribute a direct executable launch to the caller instead of the running app.
        let center = DistributedNotificationCenter.default()
        center.addObserver(self, selector: #selector(receive(_:)),
                           name: Notification.Name("com.personal.toolhub.statusUpdate"),
                           object: nil, suspensionBehavior: .deliverImmediately)
        defer { center.removeObserver(self) }
        center.postNotificationName(Notification.Name("com.personal.toolhub.requestStatus"),
                                    object: nil, userInfo: nil, deliverImmediately: true)

        let deadline = Date().addingTimeInterval(0.5)
        while status == nil, Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: deadline)
        }
        return status
    }

    @objc private func receive(_ note: Notification) {
        guard note.userInfo?["tool"] as? String == "swiftmos",
              let hasPermission = note.userInfo?["hasPermission"] as? Bool,
              let tapActive = note.userInfo?["tapActive"] as? Bool,
              let legacyConflict = note.userInfo?["legacyConflict"] as? Bool else { return }
        status = (hasPermission, tapActive, legacyConflict)
    }
}

private struct CLIStatus: Encodable {
    let config: ScrollConfiguration
    let hasPermission: Bool
    let tapActive: Bool
    let legacyConflict: Bool
    let launchAtLogin: Bool

    private enum CodingKeys: CodingKey { case hasPermission, tapActive, legacyConflict, launchAtLogin }

    func encode(to encoder: Encoder) throws {
        try config.encode(to: encoder)
        var metadata = encoder.container(keyedBy: CodingKeys.self)
        try metadata.encode(hasPermission, forKey: .hasPermission)
        try metadata.encode(tapActive, forKey: .tapActive)
        try metadata.encode(legacyConflict, forKey: .legacyConflict)
        try metadata.encode(launchAtLogin, forKey: .launchAtLogin)
    }
}
