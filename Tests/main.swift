// Unit tests for the parts of Unpill that decide things. Run them with ./scripts/test.sh.
// They need no Xcode, touch nothing outside a temporary folder, and start no apps.
import Foundation

var failures = 0
var checks = 0

func expect(_ condition: @autoclosure () -> Bool, _ what: String, line: UInt = #line) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL  line \(line): \(what)")
    }
}

func group(_ name: String, _ body: () throws -> Void) {
    let before = failures
    do { try body() } catch { failures += 1; print("FAIL  \(name): \(error)") }
    print(failures == before ? "PASS  \(name)" : "FAIL  \(name)")
}

let now = Date(timeIntervalSince1970: 1_800_000_000)
func ago(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(-seconds) }

// MARK: What a row shows

group("status: a restart in progress outranks everything") {
    expect(Rules.status(restarting: true, runsHidden: true, runs: true, exists: true, gaveUp: true) == .restarting, "restarting")
}

group("status: a hidden copy counts even after Unpill gave up") {
    expect(Rules.status(restarting: false, runsHidden: true, runs: true, exists: true, gaveUp: true) == .pillHidden, "hidden beats gave up")
    expect(Rules.status(restarting: false, runsHidden: true, runs: true, exists: false, gaveUp: false) == .pillHidden, "hidden beats missing")
}

group("status: an app that runs from somewhere else is not called missing") {
    expect(Rules.status(restarting: false, runsHidden: false, runs: true, exists: false, gaveUp: false) == .pillShowing, "runs, old path gone")
    expect(Rules.status(restarting: false, runsHidden: false, runs: false, exists: false, gaveUp: false) == .missing, "gone and not running")
}

group("status: gave up shows whether or not the app is open") {
    expect(Rules.status(restarting: false, runsHidden: false, runs: true, exists: true, gaveUp: true) == .gaveUp, "open")
    expect(Rules.status(restarting: false, runsHidden: false, runs: false, exists: true, gaveUp: true) == .gaveUp, "closed")
    expect(Rules.status(restarting: false, runsHidden: false, runs: false, exists: true, gaveUp: false) == .notOpen, "closed, not given up on")
}

group("the Restart button shows only when the running copy disagrees with the switch") {
    expect(Rules.needsRestart(.pillShowing, enabled: true), "pill shows, switch on")
    expect(!Rules.needsRestart(.pillShowing, enabled: false), "pill shows, switch off")
    expect(Rules.needsRestart(.pillHidden, enabled: false), "hidden, switch off")
    expect(!Rules.needsRestart(.pillHidden, enabled: true), "hidden, switch on")
    expect(Rules.needsRestart(.gaveUp, enabled: true), "gave up, switch on: Try Again")
    expect(!Rules.needsRestart(.notOpen, enabled: true), "not open")
    expect(!Rules.needsRestart(.missing, enabled: true), "missing")
    expect(!Rules.needsRestart(.restarting, enabled: true), "already restarting")
    expect(!Rules.needsRestart(nil, enabled: true), "unknown app")
}

// MARK: Restarting apps without asking

group("an app that keeps coming back is restarted twice a minute, then left alone") {
    expect(Rules.takeover(after: [], now: now).allowed, "first time")
    expect(Rules.takeover(after: [ago(5)], now: now).allowed, "second time")
    expect(!Rules.takeover(after: [ago(40), ago(5)], now: now).allowed, "third time inside a minute")
    expect(!Rules.takeover(after: [ago(59.9), ago(59.8)], now: now).allowed, "just inside the minute")
}

group("restarts older than a minute are forgotten") {
    let result = Rules.takeover(after: [ago(300), ago(61), ago(10)], now: now)
    expect(result.allowed, "only one of three is recent")
    expect(result.kept == [ago(10)], "the old ones are dropped, so the record can't grow")
}

group("a copy that already runs hidden is never quit because another copy opened") {
    expect(Rules.takeoverGoesAhead(copies: 1, openedTheUsualWay: 1), "one copy, opened the usual way")
    expect(Rules.takeoverGoesAhead(copies: 2, openedTheUsualWay: 2), "two copies, both the usual way")
    expect(!Rules.takeoverGoesAhead(copies: 2, openedTheUsualWay: 1), "one hidden, one new")
    expect(!Rules.takeoverGoesAhead(copies: 1, openedTheUsualWay: 0), "only the hidden copy")
    expect(!Rules.takeoverGoesAhead(copies: 0, openedTheUsualWay: 0), "the copy that opened has gone again")
}

group("at login only apps that have just opened are restarted") {
    expect(Rules.openedJustNow(ago(3), now: now), "opened 3 s ago")
    expect(Rules.openedJustNow(ago(119), now: now), "opened 119 s ago")
    expect(!Rules.openedJustNow(ago(121), now: now), "opened 121 s ago")
    expect(!Rules.openedJustNow(ago(7200), now: now), "open for two hours")
    expect(!Rules.openedJustNow(nil, now: now), "no launch time known: leave it alone")
}

group("Unpill opened by hand shows its window, even right after login") {
    expect(Rules.countsAsLoginLaunch(markedByMacOS: true, isLoginItem: false, sinceLogin: nil), "macOS says it's the login launch")
    expect(Rules.countsAsLoginLaunch(markedByMacOS: false, isLoginItem: true, sinceLogin: 20), "login item, 20 s after login")
    expect(!Rules.countsAsLoginLaunch(markedByMacOS: false, isLoginItem: false, sinceLogin: 20), "not a login item, 20 s after login")
    expect(!Rules.countsAsLoginLaunch(markedByMacOS: false, isLoginItem: true, sinceLogin: 301), "login item, long after login")
    expect(!Rules.countsAsLoginLaunch(markedByMacOS: false, isLoginItem: true, sinceLogin: nil), "login time unknown")
    expect(!Rules.countsAsLoginLaunch(markedByMacOS: false, isLoginItem: true, sinceLogin: -5), "clock went backwards")
}

// MARK: Cleaning up jobs

group("a job is unloaded only when that can't kill an app") {
    let hidden: Set = ["still.running.hidden"]
    let gone = Rules.jobsToForget(jobs: ["on.and.listed", "switched.off", "off.the.list", "still.running.hidden", "mid.restart"],
                                  enabled: ["on.and.listed"], restarting: ["mid.restart"]) { hidden.contains($0) }
    expect(gone == ["switched.off", "off.the.list"], "got \(gone)")
}

group("a job for an enabled app is kept even when the app isn't open") {
    expect(Rules.jobsToForget(jobs: ["a"], enabled: ["a"], restarting: []) { _ in false }.isEmpty, "kept")
}

// MARK: The list

group("only identifiers that are safe in a file name, a label and a session name are accepted") {
    for good in ["com.FluidApp.app", "us.zoom.xos", "org.mozilla.firefox", "com.a-b.c_d", "X"] {
        expect(ManagedApp.isUsable(bundleID: good), good)
    }
    for bad in ["", ".hidden", "../../LaunchAgents/evil", "com.a/b", "com.a b", "com.a\nb", "com.a;rm", "com.é", String(repeating: "a", count: 156)] {
        expect(!ManagedApp.isUsable(bundleID: bad), "should refuse \(bad.debugDescription.prefix(30))")
    }
}

group("the saved list survives a round trip") {
    let app = ManagedApp(bundleID: "com.example.app", path: "/Applications/Example.app", enabled: true)
    expect(ManagedApp(propertyList: app.propertyList) == app, "same app back")
}

group("a list written with `defaults write` is read: it stores switches as text") {
    func entry(_ enabled: Any) -> [String: Any] { ["bundleID": "com.example.app", "path": "/Applications/Example.app", "enabled": enabled] }
    expect(ManagedApp(propertyList: entry("1"))?.enabled == true, "\"1\"")
    expect(ManagedApp(propertyList: entry("0"))?.enabled == false, "\"0\"")
    expect(ManagedApp(propertyList: entry(true))?.enabled == true, "true")
    expect(ManagedApp(propertyList: entry(0))?.enabled == false, "0")
    expect(ManagedApp(propertyList: ["bundleID": "com.example.app", "path": "/x.app"])?.enabled == false, "no switch stored: off, never a surprise restart")
}

group("a broken entry in the saved list is dropped, not trusted") {
    expect(ManagedApp(propertyList: ["bundleID": "../evil", "path": "/x.app", "enabled": true]) == nil, "bad identifier")
    expect(ManagedApp(propertyList: ["bundleID": "com.example.app", "enabled": true]) == nil, "no path")
    expect(ManagedApp(propertyList: ["path": "/x.app", "enabled": true]) == nil, "no identifier")
    expect(ManagedApp(propertyList: "com.example.app") == nil, "not a dictionary")
}

// MARK: Jobs and sessions

group("the job starts the app's program under screen, as one argument") {
    let job = Launcher.job(for: "com.example.app", executable: "/Applications/My App.app/Contents/MacOS/My App")
    expect(job["ProgramArguments"] as? [String] == ["/usr/bin/screen", "-c", "/dev/null", "-D", "-m", "-S", "unpill.com.example.app",
                                                    "/Applications/My App.app/Contents/MacOS/My App"], "\(job["ProgramArguments"] ?? "nil")")
    expect(job["RunAtLoad"] as? Bool == true, "starts when loaded")
    expect(job["KeepAlive"] == nil, "launchd must not reopen an app the user quit")
    expect(job["EnvironmentVariables"] == nil, "no environment unless asked")
    expect(job["Label"] as? String == Launcher.label(for: "com.example.app"), "label")
}

group("the job carries the quiet start switch when there is one") {
    let job = Launcher.job(for: "com.example.app", executable: "/x", environment: ["QUIET": "1"])
    expect(job["EnvironmentVariables"] as? [String: String] == ["QUIET": "1"], "environment")
}

group("a copy is recognized as ours by the exact session name") {
    let ours = ["/usr/bin/SCREEN", "-c", "/dev/null", "-D", "-m", "-S", "unpill.com.example.app", "/Applications/Example.app/Contents/MacOS/Example"]
    expect(Launcher.isOurSession(ours, bundleID: "com.example.app"), "our session")
    expect(!Launcher.isOurSession(ours, bundleID: "com.example"), "an app whose identifier is a prefix of this one")
    expect(!Launcher.isOurSession(ours, bundleID: "com.example.app.helper"), "an app whose identifier is longer")
    expect(!Launcher.isOurSession(["/usr/bin/screen", "-S"], bundleID: "com.example.app"), "-S with nothing after it")
    expect(!Launcher.isOurSession(["/bin/echo", "unpill.com.example.app"], bundleID: "com.example.app"), "the name without -S")
    expect(!Launcher.isOurSession([], bundleID: "com.example.app"), "no arguments")
}

group("what start writes is what startedByUnpill looks for") {
    let arguments = Launcher.job(for: "com.example.app", executable: "/x")["ProgramArguments"] as? [String] ?? []
    expect(Launcher.isOurSession(arguments, bundleID: "com.example.app"), "the two agree")
}

group("a job file's name leads back to its app, and to nothing else") {
    let name = Launcher.label(for: "com.example.app") + ".plist"
    expect(Launcher.bundleID(ofJobFile: name) == "com.example.app", name)
    expect(Launcher.bundleID(ofJobFile: Launcher.label(for: "my.app.thing") + ".plist") == "my.app.thing", "an identifier with .app. in it")
    expect(Launcher.bundleID(ofJobFile: ".DS_Store") == nil, ".DS_Store")
    expect(Launcher.bundleID(ofJobFile: "com.apple.something.plist") == nil, "someone else's file")
    expect(Launcher.bundleID(ofJobFile: Launcher.label(for: "") + ".plist") == nil, "no identifier")
    expect(Launcher.bundleID(ofJobFile: Launcher.label(for: "com.example.app")) == nil, "no .plist")
}

// MARK: Reading an app from disk

let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("unpill-tests-\(ProcessInfo.processInfo.processIdentifier)")
defer { try? FileManager.default.removeItem(at: scratch) }

/// Makes a bare app bundle. `program` is the file put in Contents/MacOS, nil for none.
func makeApp(_ name: String, info: [String: Any]?, program: String?, runnable: Bool = true) throws -> URL {
    let app = scratch.appendingPathComponent(name)
    let macOS = app.appendingPathComponent("Contents/MacOS")
    try? FileManager.default.removeItem(at: app)
    try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
    if let info {
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
    }
    if let program {
        let file = macOS.appendingPathComponent(program)
        try Data("#!/bin/sh\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: runnable ? 0o755 : 0o644], ofItemAtPath: file.path)
    }
    return app
}

group("the program to start is read from the app's Info.plist") {
    let app = try makeApp("Good.app", info: ["CFBundleIdentifier": "com.example.good", "CFBundleExecutable": "Runner"], program: "Runner")
    expect(Launcher.bundleID(in: app) == "com.example.good", "identifier")
    expect(Launcher.executable(in: app) == app.appendingPathComponent("Contents/MacOS/Runner").path, "program")
}

group("without a named program, the one named after the app is used") {
    let app = try makeApp("Plain.app", info: ["CFBundleIdentifier": "com.example.plain"], program: "Plain")
    expect(Launcher.executable(in: app) == app.appendingPathComponent("Contents/MacOS/Plain").path, "falls back to the bundle's name")
}

group("an app with nothing to start is refused before anything is quit") {
    let noFile = try makeApp("NoFile.app", info: ["CFBundleIdentifier": "a.b", "CFBundleExecutable": "Gone"], program: nil)
    expect(Launcher.executable(in: noFile) == nil, "the named program doesn't exist")
    let notRunnable = try makeApp("Flat.app", info: ["CFBundleIdentifier": "a.b", "CFBundleExecutable": "Flat"], program: "Flat", runnable: false)
    expect(Launcher.executable(in: notRunnable) == nil, "the file can't be run")
    let noInfo = try makeApp("Bare.app", info: nil, program: "Bare")
    expect(Launcher.executable(in: noInfo) == nil, "no Info.plist")
    expect(Launcher.bundleID(in: noInfo) == nil, "no identifier either")
    expect(Launcher.executable(in: scratch.appendingPathComponent("Nowhere.app")) == nil, "no such app")
}

group("a program name can't point outside the app") {
    // A real, runnable file next to the app, so only the rule itself can refuse it.
    let outside = scratch.appendingPathComponent("outside")
    try Data("#!/bin/sh\n".utf8).write(to: outside)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: outside.path)
    let app = try makeApp("Sly.app", info: ["CFBundleIdentifier": "a.b", "CFBundleExecutable": "../../../outside"], program: "Sly")
    expect(FileManager.default.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/../../../outside").path), "the file is there")
    expect(Launcher.executable(in: app) == nil, "a path in CFBundleExecutable")
    let empty = try makeApp("Empty.app", info: ["CFBundleIdentifier": "a.b", "CFBundleExecutable": ""], program: "Empty")
    expect(Launcher.executable(in: empty) == nil, "an empty name")
}

group("an app that was updated in place is read again, not remembered") {
    let app = try makeApp("Updated.app", info: ["CFBundleIdentifier": "com.example.one", "CFBundleExecutable": "Old"], program: "Old")
    expect(Launcher.executable(in: app)?.hasSuffix("/Old") == true, "before the update")
    _ = try makeApp("Updated.app", info: ["CFBundleIdentifier": "com.example.two", "CFBundleExecutable": "New"], program: "New")
    expect(Launcher.executable(in: app)?.hasSuffix("/New") == true, "the new program after the update")
    expect(Launcher.bundleID(in: app) == "com.example.two", "the new identifier after the update")
}

group("an app's name loses only the .app at its end") {
    let app = try makeApp("Mapp.application Tool.app", info: ["CFBundleIdentifier": "a.b"], program: "x")
    expect(ManagedApp(bundleID: "a.b", path: app.path, enabled: true).name == "Mapp.application Tool", "got \(ManagedApp(bundleID: "a.b", path: app.path, enabled: true).name)")
}

// MARK: An app that updates itself

group("update: the new copy takes over once the hidden copy has quit") {
    expect(Rules.takesOverFromQuitCopy(hiddenLeft: 0, opened: [ago(5)], now: now), "opened 5 s before the old copy quit")
    expect(Rules.takesOverFromQuitCopy(hiddenLeft: 0, opened: [ago(3600), ago(5)], now: now), "one of two has only just opened")
}

group("update: nothing is restarted while a hidden copy is left, or for a copy that is in use") {
    expect(!Rules.takesOverFromQuitCopy(hiddenLeft: 1, opened: [ago(5)], now: now), "a hidden copy still runs")
    expect(!Rules.takesOverFromQuitCopy(hiddenLeft: 0, opened: [], now: now), "nothing is left running")
    expect(!Rules.takesOverFromQuitCopy(hiddenLeft: 0, opened: [ago(Rules.justOpened + 1)], now: now), "open for longer than two minutes")
    expect(!Rules.takesOverFromQuitCopy(hiddenLeft: 0, opened: [nil], now: now), "no known time of opening")
}

// MARK: Translations

let localization = URL(fileURLWithPath: "Localization")

func table(_ language: String, _ name: String) -> [String: String]? {
    NSDictionary(contentsOf: localization.appendingPathComponent("\(language).lproj/\(name).strings")) as? [String: String]
}

func appNames(in text: String) -> Int { text.components(separatedBy: "%@").count - 1 }

let english = Set(Strings.allCases.map(\.rawValue))
let languages = ((try? FileManager.default.contentsOfDirectory(atPath: localization.path)) ?? [])
    .filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }.sorted()

group("translations: the English file lists every text Unpill shows, and nothing else") {
    let file = table("en", "Localizable") ?? [:]
    expect(Set(file.keys) == english, "differs by \(Set(file.keys).symmetricDifference(english).sorted())")
    expect(file.allSatisfy { $0.key == $0.value }, "an English text differs from its key")
}

group("translations: every language has every text, and names the app where English does") {
    expect(languages.contains("en"), "Localization/en.lproj is missing")
    for language in languages {
        guard let texts = table(language, "Localizable") else {
            expect(false, "\(language): Localizable.strings is missing or is not a strings file")
            continue
        }
        let missing = english.subtracting(texts.keys).sorted()
        let unknown = Set(texts.keys).subtracting(english).sorted()
        expect(missing.isEmpty, "\(language): no translation for \(missing)")
        expect(unknown.isEmpty, "\(language): not a text Unpill shows: \(unknown)")
        for (key, text) in texts where english.contains(key) {
            expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language): empty translation for \"\(key)\"")
            expect(appNames(in: text) == appNames(in: key), "\(language): \"\(key)\" needs %@ exactly \(appNames(in: key)) time(s)")
            // Only a text with %@ is run through a formatter, where any other % would be read as one.
            if appNames(in: key) > 0 {
                let rest = text.replacingOccurrences(of: "%@", with: "").replacingOccurrences(of: "%%", with: "")
                expect(!rest.contains("%"), "\(language): \"\(key)\" has a % that is not %@. Write %% for a percent sign")
            }
        }
        let about = Set((table(language, "InfoPlist") ?? [:]).keys)
        expect(about == ["NSHumanReadableCopyright"], "\(language): InfoPlist.strings needs NSHumanReadableCopyright and nothing else")
    }
}

group("a text that names an app puts the name in") {
    expect(Strings.restartHelp.text("Notes") == "Quit Notes and open it again", "got \(Strings.restartHelp.text("Notes"))")
    expect(Strings.moreFor.text("100% Pure") == "More for 100% Pure", "a % in the app's name is kept as it is")
}

group("no text is written into the interface code, where it could not be translated") {
    // The places a text reaches the screen from. The app's own name is the one thing left as it is.
    let shown = try NSRegularExpression(pattern: #"(\b(Text|Button|Toggle|Label|NSMenu)\(\s*(title:\s*)?|\b(withTitle|title|messageText|informativeText|message|prompt)\s*[:=]\s*|\.(help|accessibilityLabel)\(\s*)"([^"]*)""#)
    for file in ["AppDelegate.swift", "ContentView.swift", "Model.swift"] {
        let source = try String(contentsOfFile: "Sources/\(file)", encoding: .utf8)
        for (number, line) in source.components(separatedBy: "\n").enumerated() {
            let range = NSRange(line.startIndex..., in: line)
            for match in shown.matches(in: line, range: range) {
                let literal = (line as NSString).substring(with: match.range(at: match.numberOfRanges - 1))
                expect(literal == "Unpill" || literal.isEmpty, "\(file):\(number + 1) shows \"\(literal)\" without going through Strings")
            }
        }
    }
}

try? FileManager.default.removeItem(at: scratch)
print()
print(failures == 0 ? "All \(checks) checks passed." : "\(failures) of \(checks) checks failed.")
exit(failures == 0 ? 0 : 1)
