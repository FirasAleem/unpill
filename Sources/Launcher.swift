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
    enum Failure: Error { case noExecutable, launchdRefused }

    private static let domain = "gui/\(getuid())"

    static func label(for bundleID: String) -> String { "com.firas.unpill.app.\(bundleID)" }
    /// The screen session's name. It's also how we recognize the copies we started.
    static func session(for bundleID: String) -> String { "unpill.\(bundleID)" }

    private static var jobsFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Unpill/Jobs", isDirectory: true)
    }

    private static func jobFile(for bundleID: String) -> URL {
        jobsFolder.appendingPathComponent(label(for: bundleID) + ".plist")
    }

    static func running(_ bundleID: String) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { !$0.isTerminated }
    }

    /// True when Unpill started this copy: one of its ancestors is our screen session.
    static func startedByUnpill(_ app: NSRunningApplication, bundleID: String) -> Bool {
        var pid = app.processIdentifier
        for _ in 0..<4 {
            guard let parent = Procs.parent(of: pid), parent > 1 else { return false }
            if Procs.arguments(of: parent).contains(session(for: bundleID)) { return true }
            pid = parent
        }
        return false
    }

    /// Starts the app through a launchd job. Call it only while no copy of the app is running,
    /// because replacing a job that is still running would kill the app instead of quitting it.
    static func start(_ app: ManagedApp, environment: [String: String] = [:]) async throws {
        guard let executable = Bundle(path: app.path)?.executablePath else { throw Failure.noExecutable }
        var job: [String: Any] = [
            "Label": label(for: app.bundleID),
            "ProgramArguments": ["/usr/bin/screen", "-c", "/dev/null", "-D", "-m", "-S", session(for: app.bundleID), executable]
                + app.arguments,
            "RunAtLoad": true,
            "ProcessType": "Interactive",
        ]
        if !environment.isEmpty { job["EnvironmentVariables"] = environment }
        let file = jobFile(for: app.bundleID)
        try FileManager.default.createDirectory(at: jobsFolder, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: file, options: .atomic)

        await launchctl("bootout", "\(domain)/\(label(for: app.bundleID))")
        // launchd can take a moment to let go of the old job, and refuses the new one until it has.
        for _ in 0..<12 {
            if await launchctl("bootstrap", domain, file.path) == 0 { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
        throw Failure.launchdRefused
    }

    /// Deletes the job's file. Unloading the job from launchd as well would kill a copy that is
    /// still running under it, so pass `unload` only once that copy has quit.
    static func forget(_ bundleID: String, unload: Bool) async {
        if unload { await launchctl("bootout", "\(domain)/\(label(for: bundleID))") }
        try? FileManager.default.removeItem(at: jobFile(for: bundleID))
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
