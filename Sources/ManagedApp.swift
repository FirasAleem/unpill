import AppKit

/// An app on Unpill's list.
struct ManagedApp: Identifiable, Equatable {
    var bundleID: String
    var path: String
    var enabled: Bool
    var manualRestartsOnly: Bool
    var allowsAutomaticRestarts: Bool { enabled && !manualRestartsOnly }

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

    init(bundleID: String, path: String, enabled: Bool, manualRestartsOnly: Bool = false) {
        self.bundleID = bundleID
        self.path = path
        self.enabled = enabled
        self.manualRestartsOnly = manualRestartsOnly
    }

    init?(propertyList: Any) {
        guard let d = propertyList as? [String: Any],
              let bundleID = d["bundleID"] as? String, Self.isUsable(bundleID: bundleID),
              let path = d["path"] as? String else { return nil }
        // `defaults write` stores booleans and strings alike, so accept both.
        let enabled = (d["enabled"] as? Bool) ?? ((d["enabled"] as? NSString)?.boolValue ?? false)
        // Missing in 1.3 and earlier: preserve existing behavior. If a newer setting is
        // present but unreadable, don't risk interrupting an opening document.
        let manual: Bool
        switch d["manualRestartsOnly"] {
        case nil: manual = false
        case let flag as Bool: manual = flag
        case let text as String:
            manual = !["false", "no", "0"].contains(text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        default: manual = true
        }
        self.init(bundleID: bundleID, path: path, enabled: enabled, manualRestartsOnly: manual)
    }

    var propertyList: [String: Any] {
        var record: [String: Any] = ["bundleID": bundleID, "path": path, "enabled": enabled]
        if manualRestartsOnly { record["manualRestartsOnly"] = true }
        return record
    }
}
