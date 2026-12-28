/// Display decisions only. An observed launch mode is not evidence of active sensor use.
enum RowPresentation {
    static func detail(_ status: AppStatus?, enabled: Bool) -> Strings {
        switch status {
        case nil: return .checkingStatus
        case .missing: return .missing
        case .restarting: return .restarting
        case .gaveUp: return .gaveUp
        case .notOpen: return .notOpen
        case .pillHidden: return enabled ? .runningThroughUnpill : .restartToShow
        case .pillShowing: return enabled ? .restartToHide : .openedNormally
        }
    }

    /// Don't confirm routine removal. Explain it when a running copy can retain its launch
    /// mode, when a restart is in progress, or when the state is not known yet.
    static func explainRemoval(_ status: AppStatus?) -> Bool {
        switch status {
        case nil, .pillHidden, .restarting: return true
        case .notOpen, .missing, .pillShowing, .gaveUp: return false
        }
    }
}
