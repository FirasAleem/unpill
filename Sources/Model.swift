import AppKit
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class Model: ObservableObject {
    enum Status { case missing, notOpen, pillHidden, pillShowing, restarting, failed }

    @Published private(set) var apps: [ManagedApp] = []
    @Published private(set) var status: [String: Status] = [:]
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var loginProblem: String?

    /// What an app needs to come up without opening a window, for the apps known to have such a
    /// switch. FluidVoice opens its dashboard unless it believes it was opened at login.
    private static let quietEnvironment = ["com.FluidApp.app": ["FLUID_SIMULATE_LOGIN_LAUNCH": "1"]]

    private let defaults = UserDefaults.standard
    private let startedAtLogin: Bool
    private let started = Date()
    private var restarting: Set<String> = []
    private var failed: Set<String> = []
    private var takeovers: [String: [Date]] = [:]
    private var watcher: NSKeyValueObservation?

    /// At login, apps that open themselves are seconds old and have nothing to lose by a restart.
    private var isLoginRush: Bool { startedAtLogin && Date().timeIntervalSince(started) < 90 }

    init(startedAtLogin: Bool) {
        self.startedAtLogin = startedAtLogin
        if let stored = defaults.array(forKey: "apps") {
            apps = stored.compactMap(ManagedApp.init(propertyList:))
        } else {
            setUpFirstRun()
        }
        // The list of running apps, not the workspace's launch notification: that one is never sent
        // for apps without a Dock icon, and dictation and menu bar apps are exactly those.
        watcher = NSWorkspace.shared.observe(\.runningApplications, options: [.old, .new]) { [weak self] _, change in
            let before = Set((change.oldValue ?? []).map(\.processIdentifier))
            let opened = (change.newValue ?? []).filter { !before.contains($0.processIdentifier) }
            Task { @MainActor in self?.runningAppsChanged(opened: opened) }
        }
        refresh()
        if startedAtLogin {
            for app in apps where app.enabled && status[app.bundleID] == .pillShowing { takeOver(app) }
        }
    }

    // MARK: The list

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        panel.message = "Choose an app whose microphone, camera and screen pill you want hidden."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        add(url)
    }

    func add(_ url: URL) {
        guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
              !apps.contains(where: { $0.bundleID == id }) else { return }
        apps.append(ManagedApp(bundleID: id, path: url.path, enabled: true))
        save()
    }

    func remove(_ app: ManagedApp) {
        apps.removeAll { $0.bundleID == app.bundleID }
        failed.remove(app.bundleID)
        save()
        let stillUnderUnpill = status[app.bundleID] == .pillHidden
        Task { await Launcher.forget(app.bundleID, unload: !stillUnderUnpill) }
    }

    func setEnabled(_ enabled: Bool, for app: ManagedApp) {
        guard let index = apps.firstIndex(where: { $0.bundleID == app.bundleID }) else { return }
        apps[index].enabled = enabled
        failed.remove(app.bundleID)
        save()
    }

    /// True when the running copy doesn't match the switch, so only a restart can apply it.
    func needsRestart(_ app: ManagedApp) -> Bool {
        switch status[app.bundleID] {
        case .pillShowing, .failed: return app.enabled && !Launcher.running(app.bundleID).isEmpty
        case .pillHidden: return !app.enabled
        default: return false
        }
    }

    func restart(_ app: ManagedApp) {
        Task { await replace(app, hidePill: app.enabled, quietly: true) }
    }

    func refresh() {
        var next: [String: Status] = [:]
        for app in apps {
            let id = app.bundleID
            let copies = Launcher.running(id)
            if restarting.contains(id) {
                next[id] = .restarting
            } else if copies.contains(where: { Launcher.startedByUnpill($0, bundleID: id) }) {
                next[id] = .pillHidden
            } else if failed.contains(id) {
                next[id] = .failed
            } else if !copies.isEmpty {
                next[id] = .pillShowing
            } else {
                next[id] = app.exists ? .notOpen : .missing
            }
        }
        status = next
    }

    // MARK: Open at login

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = nil
        } catch {
            loginProblem = "macOS didn’t accept the change. Check Login Items in System Settings."
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Starting and restarting apps

    private func runningAppsChanged(opened: [NSRunningApplication]) {
        refresh()
        for app in opened {
            guard let id = app.bundleIdentifier, !restarting.contains(id),
                  let managed = apps.first(where: { $0.bundleID == id }), managed.enabled,
                  !app.isTerminated, !Launcher.startedByUnpill(app, bundleID: id) else { continue }
            takeOver(managed)
        }
    }

    /// An app on the list was opened the usual way, which brings its pill back. It has only just
    /// started, so quit it and start it again through Unpill.
    private func takeOver(_ app: ManagedApp) {
        let recent = (takeovers[app.bundleID] ?? []).filter { Date().timeIntervalSince($0) < 60 }
        // An app that keeps coming back the usual way would otherwise be restarted forever.
        guard recent.count < 2 else {
            failed.insert(app.bundleID)
            refresh()
            return
        }
        takeovers[app.bundleID] = recent + [Date()]
        Task { await replace(app, hidePill: true, quietly: isLoginRush) }
    }

    private func replace(_ app: ManagedApp, hidePill: Bool, quietly: Bool) async {
        let id = app.bundleID
        guard !restarting.contains(id) else { return }
        restarting.insert(id)
        failed.remove(id)
        refresh()
        defer {
            restarting.remove(id)
            refresh()
        }

        // A polite quit: the app may still ask about unsaved work, and then it stays as it is.
        let copies = Launcher.running(id)
        copies.forEach { $0.terminate() }
        guard await wait(seconds: 8, until: { copies.allSatisfy(\.isTerminated) }) else { return }

        if hidePill {
            let environment = quietly ? Self.quietEnvironment[id] ?? [:] : [:]
            var up = (try? await Launcher.start(app, environment: environment)) != nil
            if up {
                up = await wait(seconds: 10) {
                    Launcher.running(id).contains { Launcher.startedByUnpill($0, bundleID: id) }
                }
            }
            if !up { failed.insert(id) }
        } else {
            await Launcher.forget(id, unload: true)
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: app.url, configuration: configuration)
        }
    }

    private func wait(seconds: Double, until done: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() {
            if Date() > deadline { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    // MARK: Storage

    private func save() {
        defaults.set(apps.map(\.propertyList), forKey: "apps")
        refresh()
    }

    /// Unpill only works while it is running, so the first launch turns on Open at Login.
    private func setUpFirstRun() {
        defaults.set(apps.map(\.propertyList), forKey: "apps")
        setOpensAtLogin(true)
    }

    // MARK: Uninstalling

    /// Takes back everything Unpill set up outside its own bundle: the login item, the launchd
    /// jobs and their files, and its settings. Apps that are running with their pill hidden are
    /// left alone, and open the usual way from the next time they are opened.
    func removeEverything() async {
        watcher = nil
        try? await SMAppService.mainApp.unregister()
        await Launcher.forgetEverything()
        if let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
            let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            // Removing the domain only empties the settings file, and macOS writes the empty file
            // out once more about two seconds after Unpill quits. So the file is deleted after that.
            let sweep = Process()
            sweep.executableURL = URL(fileURLWithPath: "/bin/sh")
            sweep.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; sleep 5; rm -f \"$2\"; sleep 5; rm -f \"$2\"", "sh",
                               String(ProcessInfo.processInfo.processIdentifier),
                               library.appendingPathComponent("Preferences/\(id).plist").path]
            try? sweep.run()
            try? FileManager.default.removeItem(at: library.appendingPathComponent("Saved Application State/\(id).savedState"))
        }
        apps = []
        status = [:]
    }
}
