/// A user's per-app restart choice must still hold when the quit will actually be sent,
/// not just when the launch observer scheduled the work.
enum RestartPermission {
    @MainActor static func requestQuit(
        automatic: Bool,
        current: () -> ManagedApp?,
        waitUntilReady: () async -> Void,
        quit: () -> Void
    ) async -> Bool {
        func allowed() -> Bool { !automatic || current()?.allowsAutomaticRestarts == true }
        guard allowed() else { return false }
        await waitUntilReady()
        guard allowed() else { return false }
        quit()
        return true
    }

    /// A quit which was already requested cannot be unsent. If the user opted out in the
    /// meantime, finish the in-flight restart by reopening normally, not through Unpill.
    static func needsNormalReopen(automatic: Bool, current: ManagedApp?) -> Bool {
        guard let current, current.enabled else { return true }
        return automatic && current.manualRestartsOnly
    }
}
