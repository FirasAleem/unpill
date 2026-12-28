// The test app for scripts/e2e.sh. It uses no microphone, camera or screen. It writes one line to
// probe.log beside its bundle each time it starts, and files beside its bundle change what it does:
//   bounce.flag  when started under Unpill, open itself the usual way again and quit, like an app
//                that insists on being opened by the system
//   child.flag   when started under Unpill, start a helper (sleep 41) and quit, like an updater
import AppKit

let folder = Bundle.main.bundleURL.deletingLastPathComponent()
let underUnpill = ProcessInfo.processInfo.environment["STY"] != nil
func flag(_ name: String) -> Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) }
func run(_ tool: String, _ arguments: [String], wait: Bool) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    do { try process.run() } catch { exit(1) }
    if wait { process.waitUntilExit() }
    else { try? String(process.processIdentifier).write(to: folder.appendingPathComponent("child.pid"), atomically: true, encoding: .utf8) }
}

let line = "\(getpid()) \(underUnpill ? "hidden" : "usual") \(Bundle.main.bundlePath)\n"
let log = folder.appendingPathComponent("probe.log")
if let handle = try? FileHandle(forWritingTo: log) {
    handle.seekToEndOfFile()
    handle.write(Data(line.utf8))
    try? handle.close()
} else {
    try? Data(line.utf8).write(to: log)
}

if underUnpill, flag("bounce.flag") {
    // `open` hands its own environment on, so drop the mark of the screen session first.
    run("/usr/bin/env", ["-u", "STY", "/usr/bin/open", "-n", "-g", Bundle.main.bundlePath], wait: true)
    exit(0)
}
if underUnpill, flag("child.flag") {
    run("/bin/sleep", ["41"], wait: false)
    exit(0)
}

// Record what Launch Services actually delivered, along with the process that received it.
final class Receiver: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        let value = url.isFileURL ? url.path : url.absoluteString
        try? "\(getpid()) \(value)".write(to: folder.appendingPathComponent("received"), atomically: true, encoding: .utf8)
    }
}
let receiver = Receiver()
let app = NSApplication.shared
app.delegate = receiver
app.setActivationPolicy(.accessory)
// Never outlive a test run.
DispatchQueue.main.asyncAfter(deadline: .now() + 300) { exit(0) }
app.run()
