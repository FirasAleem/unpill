import Foundation

@main enum ManualRestartsTests {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ ok: Bool, _ why: String) {
            precondition(ok, why)
            checks += 1
        }

        let base: [String: Any] = ["bundleID": "com.example.Editor", "path": "/Example.app", "enabled": true]
        func parse(_ flag: Any?) -> ManagedApp {
            var plist = base
            plist["manualRestartsOnly"] = flag
            return ManagedApp(propertyList: plist)!
        }
        let legacy = parse(nil)
        check(!legacy.manualRestartsOnly && legacy.allowsAutomaticRestarts, "legacy 1.3 record gets no new behavior")
        check(legacy.propertyList["manualRestartsOnly"] == nil, "unmodified records keep the old storage format")
        check(!ManagedApp(bundleID: "com.FluidApp.app", path: "/Example.app", enabled: true).manualRestartsOnly,
              "FluidVoice and all other apps keep their existing default")
        for value: Any in [false, "NO", "0", " false \n"] { check(!parse(value).manualRestartsOnly, "false setting") }
        for value: Any in [true, "yes", "1", "unknown", ["malformed"]] { check(parse(value).manualRestartsOnly, "manual or unreadable setting") }
        let manual = parse(true)
        let encoded = try PropertyListSerialization.data(fromPropertyList: manual.propertyList, format: .binary, options: 0)
        let reloaded = ManagedApp(propertyList: try PropertyListSerialization.propertyList(from: encoded, options: [], format: nil))
        check(reloaded == manual && reloaded?.allowsAutomaticRestarts == false, "opt-in survives writing and reopening")
        var disabled = legacy
        disabled.enabled = false
        check(!disabled.allowsAutomaticRestarts, "disabled apps never auto-restart")
        var normal = manual
        normal.manualRestartsOnly = false
        check(normal.allowsAutomaticRestarts && normal.propertyList["manualRestartsOnly"] == nil, "opting back out restores the old policy")
        let separate = [legacy.bundleID: manual, "com.FluidApp.app": ManagedApp(bundleID: "com.FluidApp.app", path: "/FluidVoice.app", enabled: true)]
        check(separate[legacy.bundleID]?.allowsAutomaticRestarts == false && separate["com.FluidApp.app"]?.allowsAutomaticRestarts == true, "policy is per app")

        // No app processes are used: a fixture holds the document/URL passed at opening.
        // A simulated quit discards that event, matching the documented limitation.
        let document = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + " + 100%.txt")
        try Data("unsaved opening context".utf8).write(to: document)
        defer { try? FileManager.default.removeItem(at: document) }
        let web = URL(string: "https://example.invalid/entry?from=mail%20link#chapter-2")!
        for payload in [document, web] {
            var pending: URL? = payload
            var called = [String]()
            let requested = await RestartPermission.requestQuit(automatic: true, current: { reloaded }, waitUntilReady: {
                called.append("wait")
            }, quit: {
                called.append("quit"); pending = nil
            })
            check(!requested && called.isEmpty && pending == payload, "manual policy leaves full opening URL or file unchanged")
        }
        for afterWait: ManagedApp? in [manual, nil, disabled] {
            var current: ManagedApp? = legacy
            var calls = [String]()
            let requested = await RestartPermission.requestQuit(automatic: true, current: { current }, waitUntilReady: {
                calls.append("wait")
                await Task.yield()
                current = afterWait
            }, quit: { calls.append("quit") })
            check(!requested && calls == ["wait"], "opt out, removal, or disabling during the wait cancels the queued quit")
        }
        var explicitCalls = [String]()
        let explicit = await RestartPermission.requestQuit(automatic: false, current: { manual }, waitUntilReady: {
            explicitCalls.append("wait")
        }, quit: { explicitCalls.append("quit") })
        check(explicit && explicitCalls == ["wait", "quit"], "explicit Restart remains available without enabling automatic restarts")
        var legacyQuits = 0
        let permitted = await RestartPermission.requestQuit(automatic: true, current: { legacy }, waitUntilReady: {}) { legacyQuits += 1 }
        check(permitted && legacyQuits == 1, "unchanged preference preserves normal restart behavior")
        for record: ManagedApp? in [manual, disabled, nil] {
            check(RestartPermission.needsNormalReopen(automatic: true, current: record), "after an irreversible quit, reopen normally if opted out")
        }
        check(!RestartPermission.needsNormalReopen(automatic: false, current: manual), "an explicitly requested restart still follows the enabled switch")
        let languages = try FileManager.default.contentsOfDirectory(atPath: "Localization").filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }.sorted()
        check(languages.contains("en") && languages.count > 1, "translations found")
        for language in languages {
            let file = URL(fileURLWithPath: "Localization/\(language).lproj/Localizable.strings")
            let table = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as! [String:String]
            check(Set(table.keys) == Set(Strings.allCases.map(\.rawValue)), "\(language) table is complete")
            check(table[Strings.loginFooter.rawValue]!.contains(table[Strings.manualRestartsOnly.rawValue]!), "\(language) explanation matches its menu label")
        }
        print("Passed \(checks) migration, normal launch, file/link, race, and localization checks.")
    }
}
