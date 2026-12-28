import AppKit
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class Model: ObservableObject {
    typealias Status = AppStatus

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
    /// Apps that are being quit and started again right now.
    private var restarting: Set<String> = []
    /// Apps Unpill no longer restarts by itself. One leaves this set when it runs with its pill
    /// hidden, or when the user asks again.
    private var gaveUp: Set<String> = []
    private var takeovers: [String: [Date]] = [:]
    /// Apps with a copy that opened beside the hidden one and was left alone for that reason.
    private var leftAlone: Set<String> = []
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
            let after = Set((change.newValue ?? []).map(\.processIdentifier))
            let opened = (change.newValue ?? []).filter { !before.contains($0.processIdentifier) }
            // Only that something quit: macOS often no longer says which app a copy that has
            // gone belonged to.
            let someQuit = !before.isSubset(of: after)
            Task { @MainActor in self?.runningAppsChanged(opened: opened, someQuit: someQuit) }
        }
        refresh()
        sweepJobs()
        if startedAtLogin {
            // Only copies that opened in the last two minutes. Anything that has been open for
            // longer is in use, and waits for its Restart button.
            for app in apps where app.allowsAutomaticRestarts {
                let justOpened = strays(of: app.bundleID).contains { Rules.openedJustNow($0.launchDate, now: Date()) }
                if justOpened { takeOver(app) }
            }
        }
    }

    // MARK: The list

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = Strings.choosePrompt.text
        panel.message = Strings.chooseMessage.text
        guard panel.runModal() == .OK, let url = panel.url else { return }
        add(url)
    }

    func add(_ url: URL) {
        guard let id = Launcher.bundleID(in: url), ManagedApp.isUsable(bundleID: id),
              id != Bundle.main.bundleIdentifier, !apps.contains(where: { $0.bundleID == id }) else { return }
        apps.append(ManagedApp(bundleID: id, path: url.path, enabled: true))
        save()
    }

    func remove(_ app: ManagedApp) {
        apps.removeAll { $0.bundleID == app.bundleID }
        gaveUp.remove(app.bundleID)
        takeovers[app.bundleID] = nil
        save()
        sweepJobs()
    }

    func setEnabled(_ enabled: Bool, for app: ManagedApp) {
        guard let index = apps.firstIndex(where: { $0.bundleID == app.bundleID }) else { return }
        apps[index].enabled = enabled
        gaveUp.remove(app.bundleID)
        save()
        sweepJobs()
    }

    /// Changing this preference does not itself restart or quit the app.
    func setManualRestartsOnly(_ on: Bool, for app: ManagedApp) {
        guard let i = apps.firstIndex(where: { $0.bundleID == app.bundleID }),
              apps[i].manualRestartsOnly != on else { return }
        apps[i].manualRestartsOnly = on
        if on { leftAlone.remove(app.bundleID) }
        save()
    }

    /// True when the running copy doesn't match the switch, so only a restart can apply it.
    func needsRestart(_ app: ManagedApp) -> Bool {
        Rules.needsRestart(status[app.bundleID], enabled: app.enabled)
    }

    func restart(_ app: ManagedApp) {
        guard restarting.insert(app.bundleID).inserted else { return }
        Task { await replace(app, hidePill: app.enabled, quietly: true, takeover: false) }
    }

    func refresh() {
        findMovedApps()
        var next: [String: Status] = [:]
        for app in apps {
            let id = app.bundleID
            let copies = Launcher.running(id)
            let runsHidden = copies.contains { Launcher.startedByUnpill($0, bundleID: id) }
            // Running with its pill hidden is what was wanted, so the app is no longer given up on.
            if runsHidden && !restarting.contains(id) { gaveUp.remove(id) }
            next[id] = Rules.status(restarting: restarting.contains(id), runsHidden: runsHidden,
                                    runs: !copies.isEmpty, exists: app.exists, gaveUp: gaveUp.contains(id))
        }
        status = next
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// An app that is no longer where the list has it is looked for again: first where a running
    /// copy is, then wherever macOS knows that app to be.
    private func findMovedApps() {
        var found = false
        for index in apps.indices where !apps[index].exists {
            let id = apps[index].bundleID
            let place = Launcher.running(id).compactMap(\.bundleURL).first ?? knownPlace(of: id)
            guard let place, Launcher.bundleID(in: place) == id else { continue }
            apps[index].path = place.path
            found = true
        }
        if found { defaults.set(apps.map(\.propertyList), forKey: "apps") }
    }

    /// Where macOS knows the app to be. A copy in the Trash doesn't count.
    private func knownPlace(of id: String) -> URL? {
        guard let place = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
              !place.path.contains("/.Trash") else { return nil }
        return place
    }

    // MARK: Open at login

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        opensAtLogin = SMAppService.mainApp.status == .enabled
        // macOS can accept the request and still keep the item off until it is allowed in Settings.
        loginProblem = opensAtLogin == on ? nil : Strings.loginProblem.text
    }

    // MARK: Starting and restarting apps

    private func hidden(of id: String) -> [NSRunningApplication] {
        Launcher.running(id).filter { Launcher.startedByUnpill($0, bundleID: id) }
    }

    /// Copies that were opened the usual way, so their pill shows.
    private func strays(of id: String) -> [NSRunningApplication] {
        Launcher.running(id).filter { !Launcher.startedByUnpill($0, bundleID: id) }
    }

    private func runningAppsChanged(opened: [NSRunningApplication], someQuit: Bool) {
        refresh()
        sweepJobs()
        for app in opened {
            guard let id = app.bundleIdentifier, !restarting.contains(id), !gaveUp.contains(id),
                  let managed = apps.first(where: { $0.bundleID == id }), managed.allowsAutomaticRestarts,
                  !app.isTerminated, !Launcher.startedByUnpill(app, bundleID: id) else { continue }
            takeOver(managed)
        }
        // An app that updates itself opens the new version before the old one quits, so the new
        // copy was left alone when it opened. Once the hidden copy has gone, it is its turn.
        guard someQuit else { return }
        for id in Array(leftAlone) {
            let hiddenLeft = hidden(of: id).count
            if hiddenLeft == 0 { leftAlone.remove(id) }
            guard !restarting.contains(id), !gaveUp.contains(id),
                  let managed = apps.first(where: { $0.bundleID == id }), managed.allowsAutomaticRestarts,
                  Rules.takesOverFromQuitCopy(hiddenLeft: hiddenLeft, opened: strays(of: id).map(\.launchDate), now: Date()) else { continue }
            takeOver(managed)
        }
    }

    /// An app on the list was opened the usual way, which brings its pill back. It has only just
    /// started, so quit it and start it again through Unpill.
    private func takeOver(_ app: ManagedApp) {
        let id = app.bundleID
        guard app.allowsAutomaticRestarts, !restarting.contains(id) else { return }
        // A copy that opens beside a hidden one is left alone, and that is not a try: it must not
        // use up one of the restarts the app is allowed.
        let opened = strays(of: id).count
        guard Rules.takeoverGoesAhead(copies: Launcher.running(id).count, openedTheUsualWay: opened) else {
            if opened > 0 { leftAlone.insert(id) }
            return
        }
        let now = Date()
        let (allowed, recent) = Rules.takeover(after: takeovers[id] ?? [], now: now)
        // An app that keeps coming back the usual way would otherwise be restarted forever.
        guard allowed else {
            gaveUp.insert(id)
            refresh()
            return
        }
        takeovers[id] = recent + [now]
        restarting.insert(id)
        Task { await replace(app, hidePill: true, quietly: isLoginRush, takeover: true) }
    }

    /// Quits the app and opens it again, with its pill hidden or the usual way. The caller has
    /// already put the app in `restarting`.
    private func replace(_ app: ManagedApp, hidePill: Bool, quietly: Bool, takeover: Bool) async {
        let id = app.bundleID
        refresh()
        defer {
            restarting.remove(id)
            refresh()
            sweepJobs()
        }

        if takeover && !apps.contains(where: { $0.bundleID == id && $0.allowsAutomaticRestarts }) { return }
        let copies = Launcher.running(id)
        let opened = strays(of: id)
        if takeover {
            // Nothing to do if the copy that opened has gone again. And a copy that is already
            // hidden is never quit over a second copy opening beside it.
            guard Rules.takeoverGoesAhead(copies: copies.count, openedTheUsualWay: opened.count) else { return }
        }

        // Before anything is quit, be sure there is something to start afterwards: the copy that
        // is open, else the app where the list has it, else wherever macOS knows it to be.
        let places = [copies.first?.bundleURL, app.exists ? app.url : nil, knownPlace(of: id)].compactMap { $0 }
        let place = places.first { Launcher.bundleID(in: $0) == id && Launcher.executable(in: $0) != nil }
        guard let place, let executable = Launcher.executable(in: place) else {
            if hidePill { gaveUp.insert(id) }
            return
        }

        // A polite quit, sent once the app can hear it: the app may still ask about unsaved work,
        // and then it stays as it is.
        let requested = await RestartPermission.requestQuit(automatic: takeover, current: {
            self.apps.first { $0.bundleID == id }
        }, waitUntilReady: {
            _ = await self.wait(seconds: 3) { copies.allSatisfy { $0.isFinishedLaunching || $0.isTerminated } }
        }, quit: {
            copies.forEach { $0.terminate() }
        })
        guard requested else { return }
        guard await wait(seconds: 8, until: { copies.allSatisfy(\.isTerminated) }) else { return }

        // The app may have been switched off or taken off the list while it was quitting.
        let current = apps.first { $0.bundleID == id }
        if hidePill && !RestartPermission.needsNormalReopen(automatic: takeover, current: current) {
            let environment = quietly ? Self.quietEnvironment[id] ?? [:] : [:]
            var up = (try? await Launcher.start(id, executable: executable, environment: environment)) != nil
            if up { up = await wait(seconds: 10) { !self.hidden(of: id).isEmpty } }
            if !up { gaveUp.insert(id) }
        } else {
            await Launcher.forget(id)
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: place, configuration: configuration)
        }
    }

    /// Unloads and deletes the jobs nobody needs any more: those of apps that are switched off or
    /// no longer on the list. A job whose app is still running under it is left until that app
    /// quits, because unloading it would kill the app.
    private func sweepJobs() {
        let enabled = Set(apps.filter(\.enabled).map(\.bundleID))
        let unused = Rules.jobsToForget(jobs: Launcher.jobIDs(), enabled: enabled, restarting: restarting) {
            !self.hidden(of: $0).isEmpty
        }
        for id in unused { Task { await Launcher.forget(id) } }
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
            // out once more about two seconds after Unpill quits. The window's saved state can come
            // back the same way. So both are deleted after Unpill has gone.
            let sweep = Process()
            sweep.executableURL = URL(fileURLWithPath: "/bin/sh")
            sweep.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; for n in 1 2; do sleep 5; rm -f \"$2\"; rm -rf \"$3\"; done", "sh",
                               String(ProcessInfo.processInfo.processIdentifier),
                               library.appendingPathComponent("Preferences/\(id).plist").path,
                               library.appendingPathComponent("Saved Application State/\(id).savedState").path]
            try? sweep.run()
        }
        apps = []
        status = [:]
    }
}
