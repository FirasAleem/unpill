import AppKit

/// An app on Unpill's list.
struct ManagedApp: Identifiable, Equatable {
    var bundleID: String
    var path: String
    var enabled: Bool

    var id: String { bundleID }
    var url: URL { URL(fileURLWithPath: path) }
    var exists: Bool { FileManager.default.fileExists(atPath: path) }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: path) }
    var name: String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The identifier ends up in a file name, a launchd label and a screen session name, so only
    /// the characters a bundle identifier is meant to have are accepted.
    static func isUsable(bundleID: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        return !bundleID.isEmpty && bundleID.count <= 155 && !bundleID.hasPrefix(".")
            && bundleID.unicodeScalars.allSatisfy(allowed.contains)
    }

    init(bundleID: String, path: String, enabled: Bool) {
        self.bundleID = bundleID
        self.path = path
        self.enabled = enabled
    }

    init?(propertyList: Any) {
        guard let d = propertyList as? [String: Any],
              let bundleID = d["bundleID"] as? String, Self.isUsable(bundleID: bundleID),
              let path = d["path"] as? String else { return nil }
        // `defaults write` stores booleans and strings alike, so accept both.
        let enabled = (d["enabled"] as? Bool) ?? ((d["enabled"] as? NSString)?.boolValue ?? false)
        self.init(bundleID: bundleID, path: path, enabled: enabled)
    }

    var propertyList: [String: Any] { ["bundleID": bundleID, "path": path, "enabled": enabled] }
}
