import AppKit

/// Starts an app so that macOS draws no pill for it.
///
/// Control Center draws the microphone, camera and screen pill for the app it holds responsible.
/// When launchd starts a system tool that stays running and the app runs beneath it, Control Center
/// files the use under "System" and asks for no pill. The colored dot is drawn elsewhere and stays.
///
/// The tool is `screen`: launchd → screen → login → the app. It's the wrapper that was checked with
/// all three (microphone, camera, screen capture), and under it the app kept its own permissions.
/// `sh -c`, `time` and `script` hid the pill for screen capture too; `env` and a direct start don't,
/// because then nothing stays running above the app.
enum Launcher {
    enum Failure: Error { case launchdRefused }

    private static let domain = "gui/\(getuid())"

    /// Everything Unpill leaves on disk or in launchd carries its own bundle identifier.
    private static let ownID = Bundle.main.bundleIdentifier ?? "unpill"

    static func label(for bundleID: String) -> String { "\(ownID).app.\(bundleID)" }
    /// The screen session's name. It's also how we recognize the copies we started.
    static func session(for bundleID: String) -> String { "unpill.\(bundleID)" }

    private static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(ownID, isDirectory: true)
    }

    private static var jobsFolder: URL { supportFolder.appendingPathComponent("Jobs", isDirectory: true) }

    private static func jobFile(for bundleID: String) -> URL {
        jobsFolder.appendingPathComponent(label(for: bundleID) + ".plist")
    }

    /// The apps that have a job file, whether or not they are still on the list.
    static func jobIDs() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: jobsFolder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { bundleID(ofJobFile: $0.lastPathComponent) }
    }

    /// The app a job file belongs to, or nil if the file isn't one of ours.
    static func bundleID(ofJobFile name: String) -> String? {
        let prefix = label(for: "")
        guard name.hasPrefix(prefix), name.hasSuffix(".plist") else { return nil }
        let id = String(name.dropFirst(prefix.count).dropLast(".plist".count))
        return ManagedApp.isUsable(bundleID: id) ? id : nil
    }

    // MARK: Reading an app

    /// An app's Info.plist, read from disk each time. `Bundle` keeps its first answer for as long
    /// as Unpill runs, which goes stale when the app is updated or replaced.
    private static func info(in bundle: URL) -> NSDictionary? {
        NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist"))
    }

    static func bundleID(in bundle: URL) -> String? {
        info(in: bundle)?["CFBundleIdentifier"] as? String
    }

    /// The file to start, or nil if the bundle has none that can run.
    static func executable(in bundle: URL) -> String? {
        guard let info = info(in: bundle) else { return nil }
        let name = info["CFBundleExecutable"] as? String ?? bundle.deletingPathExtension().lastPathComponent
        guard !name.isEmpty, !name.contains("/") else { return nil }
        let path = bundle.appendingPathComponent("Contents/MacOS").appendingPathComponent(name).path
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    // MARK: Running copies

    static func running(_ bundleID: String) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { !$0.isTerminated }
    }

    /// True when Unpill started this copy: one of its ancestors is our screen session.
    static func startedByUnpill(_ app: NSRunningApplication, bundleID: String) -> Bool {
        var pid = app.processIdentifier
        for _ in 0..<4 {
            guard let parent = Procs.parent(of: pid), parent > 1 else { return false }
            if isOurSession(Procs.arguments(of: parent), bundleID: bundleID) { return true }
            pid = parent
        }
        return false
    }

    /// True for the command line of the screen session Unpill starts this app under. The session
    /// name has to be the whole value of `-S`: one app's identifier can begin with another's.
    static func isOurSession(_ arguments: [String], bundleID: String) -> Bool {
        guard let flag = arguments.firstIndex(of: "-S"), arguments.indices.contains(flag + 1) else { return false }
        return arguments[flag + 1] == session(for: bundleID)
    }

    // MARK: Jobs

    /// The launchd job that runs the app under `screen`. `-D -m` keeps screen in the foreground
    /// with no terminal attached, so launchd sees the job as running for as long as the app does.
    static func job(for bundleID: String, executable: String, environment: [String: String] = [:]) -> [String: Any] {
        var job: [String: Any] = [
            "Label": label(for: bundleID),
            "ProgramArguments": ["/usr/bin/screen", "-c", "/dev/null", "-D", "-m", "-S", session(for: bundleID), executable],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
        ]
        if !environment.isEmpty { job["EnvironmentVariables"] = environment }
        return job
    }

    /// Starts the app through a launchd job. Call it only while no copy of the app is running,
    /// because replacing a job that is still running would kill the app instead of quitting it.
    static func start(_ bundleID: String, executable: String, environment: [String: String] = [:]) async throws {
        let file = jobFile(for: bundleID)
        try FileManager.default.createDirectory(at: jobsFolder, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: job(for: bundleID, executable: executable, environment: environment),
                                           format: .xml, options: 0).write(to: file, options: .atomic)

        await launchctl("bootout", "\(domain)/\(label(for: bundleID))")
        // launchd can take a moment to let go of the old job, and refuses the new one until it has.
        for _ in 0..<12 {
            if await launchctl("bootstrap", domain, file.path) == 0 { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
        throw Failure.launchdRefused
    }

    /// Unloads the app's job and deletes its file. Unloading kills whatever still runs under the
    /// job, so call it only once the app has quit.
    static func forget(_ bundleID: String) async {
        await launchctl("bootout", "\(domain)/\(label(for: bundleID))")
        try? FileManager.default.removeItem(at: jobFile(for: bundleID))
    }

    /// Removes every job file. Jobs whose app is still running under them stay loaded until that
    /// app quits, because unloading one would kill its app. launchd drops them at logout.
    static func forgetEverything() async {
        for bundleID in jobIDs() {
            let stillRunning = running(bundleID).contains { startedByUnpill($0, bundleID: bundleID) }
            if !stillRunning { await launchctl("bootout", "\(domain)/\(label(for: bundleID))") }
        }
        try? FileManager.default.removeItem(at: supportFolder)
    }

    @discardableResult
    private static func launchctl(_ arguments: String...) async -> Int32 {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { continuation.resume(returning: -1) }
        }
    }
}
