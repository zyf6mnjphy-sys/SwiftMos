import Foundation
import SwiftMosCore

struct LaunchAgent {
    private static let installPath = "/Applications/SwiftMos.app"
    private let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")

    private var plist: URL {
        directory.appendingPathComponent(ScrollConfiguration.bundleIdentifier).appendingPathExtension("plist")
    }

    var isEnabled: Bool { FileManager.default.fileExists(atPath: plist.path) }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let agent: [String: Any] = [
                "Label": ScrollConfiguration.bundleIdentifier,
                "ProgramArguments": ["/usr/bin/open", "-g", "-a", Self.installPath],
                "LimitLoadToSessionType": "Aqua",
                "RunAtLoad": true,
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: agent, format: .xml, options: 0)
            try data.write(to: plist, options: .atomic)
        } else if isEnabled {
            try FileManager.default.removeItem(at: plist)
        }
    }
}
