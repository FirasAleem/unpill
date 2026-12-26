import Foundation

/// What a row in the list shows for its app.
enum AppStatus: Equatable { case missing, notOpen, pillHidden, pillShowing, restarting, gaveUp }

/// The decisions Unpill makes about other people's apps. They touch nothing outside their
/// arguments, so `./scripts/test.sh` can check each of them.
enum Rules {
    /// An app that keeps coming back the usual way is restarted this many times a minute, no more.
    static let takeoversAMinute = 2
    /// Only a copy younger than this is restarted without asking: at login, and when it is left
    /// behind by the copy with the hidden pill.
    static let justOpened: TimeInterval = 120
    /// How long after login a launch of Unpill itself still counts as its login launch.
    static let loginRush: TimeInterval = 300

    static func status(restarting: Bool, runsHidden: Bool, runs: Bool, exists: Bool, gaveUp: Bool) -> AppStatus {
        if restarting { return .restarting }
        if runsHidden { return .pillHidden }
        if runs { return gaveUp ? .gaveUp : .pillShowing }
        if !exists { return .missing }
        return gaveUp ? .gaveUp : .notOpen
    }

    /// True when the running copy doesn't match the switch, so only a restart can apply it.
    static func needsRestart(_ status: AppStatus?, enabled: Bool) -> Bool {
        switch status {
        case .pillShowing, .gaveUp: return enabled
        case .pillHidden: return !enabled
        default: return false
        }
    }

    /// Whether an app that opened the usual way may be restarted once more. `earlier` holds the
    /// times of its earlier restarts. `kept` is what is still worth remembering of them.
    static func takeover(after earlier: [Date], now: Date) -> (allowed: Bool, kept: [Date]) {
        let recent = earlier.filter { now.timeIntervalSince($0) < 60 }
        return (recent.count < takeoversAMinute, recent)
    }

    /// A takeover quits every running copy, so it only goes ahead when every one of them was
    /// opened the usual way. A copy that already runs with its pill hidden is never quit because
    /// another copy opened beside it.
    static func takeoverGoesAhead(copies: Int, openedTheUsualWay: Int) -> Bool {
        openedTheUsualWay > 0 && openedTheUsualWay == copies
    }

    /// An app that has been open for a while is in use and is left to its Restart button.
    static func openedJustNow(_ launchDate: Date?, now: Date) -> Bool {
        guard let launchDate else { return false }
        return now.timeIntervalSince(launchDate) < justOpened
    }

    /// An app that updates itself opens the new version a moment before the old one quits. While
    /// both run, the new copy is left alone. Once no copy with a hidden pill is left, a copy that
    /// has only just opened takes its place. `opened` holds when each remaining copy was opened.
    static func takesOverFromQuitCopy(hiddenLeft: Int, opened: [Date?], now: Date) -> Bool {
        hiddenLeft == 0 && opened.contains { openedJustNow($0, now: now) }
    }

    /// The jobs to unload and delete: those of apps that are switched off or no longer on the
    /// list. One whose app still runs under it, or is being restarted, stays, because unloading a
    /// job kills its app.
    static func jobsToForget(jobs: [String], enabled: Set<String>, restarting: Set<String>,
                             runsHidden: (String) -> Bool) -> [String] {
        jobs.filter { !enabled.contains($0) && !restarting.contains($0) && !runsHidden($0) }
    }

    /// Whether Unpill itself was opened by macOS at login, when it shows no window. macOS marks
    /// such a launch. Without the mark, a launch soon after login counts too, but only while
    /// Unpill is a login item: otherwise someone opened it by hand.
    static func countsAsLoginLaunch(markedByMacOS: Bool, isLoginItem: Bool, sinceLogin: TimeInterval?) -> Bool {
        if markedByMacOS { return true }
        guard isLoginItem, let sinceLogin else { return false }
        return (0..<loginRush).contains(sinceLogin)
    }
}
