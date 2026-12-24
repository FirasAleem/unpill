import AppKit

/// An app on Unpill's list.
struct ManagedApp: Identifiable, Equatable {
    var bundleID: String
    var path: String
    var enabled: Bool
    /// Extra launch arguments. No interface sets these; the test script uses them.
    var arguments: [String] = []

    var id: String { bundleID }
    var url: URL { URL(fileURLWithPath: path) }
    var exists: Bool { FileManager.default.fileExists(atPath: path) }
    var name: String { FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "") }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: path) }

    init(bundleID: String, path: String, enabled: Bool, arguments: [String] = []) {
        self.bundleID = bundleID
        self.path = path
        self.enabled = enabled
        self.arguments = arguments
    }

    init?(propertyList: Any) {
        guard let d = propertyList as? [String: Any],
              let bundleID = d["bundleID"] as? String, let path = d["path"] as? String else { return nil }
        // `defaults write` stores booleans and strings alike, so accept both.
        let enabled = (d["enabled"] as? Bool) ?? ((d["enabled"] as? NSString)?.boolValue ?? false)
        self.init(bundleID: bundleID, path: path, enabled: enabled, arguments: d["arguments"] as? [String] ?? [])
    }

    var propertyList: [String: Any] {
        var d: [String: Any] = ["bundleID": bundleID, "path": path, "enabled": enabled]
        if !arguments.isEmpty { d["arguments"] = arguments }
        return d
    }
}
