import Foundation

/// Every piece of text Unpill shows. The raw value is the English text, and it is also the key a
/// translation is filed under in `Localization/<language>.lproj/Localizable.strings`.
/// A new text goes here, and into the English file, or `./scripts/test.sh` fails.
enum Strings: String, CaseIterable {
    // The window
    case noApps = "No apps yet. Add one to hide its pill."
    case addApp = "Add App…"
    case listHeader = "Hide the Pill For"
    case listFooter = "While an app’s pill is hidden, macOS no longer names that app when it uses the microphone, camera or screen. The colored dot in the menu bar, or the green light beside a built in camera, still shows that something is in use, and Control Center lists it as System. You also lose the pill’s microphone mode menu for that app."
    case manualRestartsOnly = "Only Restart When I Ask"
    case openAtLogin = "Open at Login"
    case loginFooter = "Unpill stays on when this window closes. Enabled apps normally restart once on opening. For a browser or document app, click its … button in the list above and choose Only Restart When I Ask, so Unpill won’t interrupt a file or link as it opens."
    case loginProblem = "macOS didn’t accept the change. Check Login Items in System Settings."
    case picture = "Unpill removes the camera, microphone and screen sharing pills from the menu bar. Only the small colored dot is left."

    // A row
    case restart = "Restart"
    case tryAgain = "Try Again"
    case restartHelp = "Quit %@ and open it again"
    case showInFinder = "Show in Finder"
    case removeFromList = "Remove from List"
    case moreFor = "More for %@"
    case missing = "Can’t find this app any more"
    case restarting = "Restarting…"
    case gaveUp = "Couldn’t open it without the pill"
    case notOpen = "Not open"
    case checkingStatus = "Checking app status…"
    case removeQuestion = "Remove %@ from the list?"
    case removalExplanation = "Removing it won’t restart the app. If a copy is running through Unpill, quit and reopen it normally when you’re ready. That restores the app name in Control Center and any microphone modes the app supports."
    case runningThroughUnpill = "Running through Unpill"
    case openedNormally = "Opened normally"
    case restartToHide = "Restart to hide the pill"
    case restartToShow = "Restart to show the pill again"

    // Choosing an app
    case choosePrompt = "Add"
    case chooseMessage = "Choose an app whose microphone, camera and screen pill you want hidden."

    // Alerts
    case moveFirst = "Move Unpill to the Applications folder first"
    case moveFirstDetail = "macOS is running this copy from a temporary place, so Unpill can’t open at login from here. Quit, drag Unpill into Applications in the Finder, then open it from there."
    case quit = "Quit"
    case uninstallQuestion = "Uninstall Unpill?"
    case uninstallDetail = "This removes Unpill’s settings and its login item, and moves Unpill to the Trash. Apps that are open with their pill hidden stay that way until you quit them. After that they open the usual way, with the pill."
    case uninstall = "Uninstall"
    case cancel = "Cancel"

    // The line under the version in About Unpill
    case motto = "Shows the dot, not the pill."

    // The menu bar
    case aboutUnpill = "About Unpill"
    case uninstallUnpill = "Uninstall Unpill…"
    case hideUnpill = "Hide Unpill"
    case hideOthers = "Hide Others"
    case showAll = "Show All"
    case quitUnpill = "Quit Unpill"
    case file = "File"
    case closeWindow = "Close Window"
    case window = "Window"
    case minimize = "Minimize"

    /// The text in the language macOS picked for Unpill, or the English text if it has none.
    var text: String { Bundle.main.localizedString(forKey: rawValue, value: rawValue, table: nil) }

    /// For a text that names an app: `%@` becomes the name.
    func text(_ name: String) -> String { String(format: text, name) }
}
