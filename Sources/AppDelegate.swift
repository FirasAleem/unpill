import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var model: Model!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A downloaded app that was never moved in the Finder runs from a temporary copy of
        // itself. A login item registered from there would point at nothing after a restart.
        if Bundle.main.bundlePath.contains("/AppTranslocation/") {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Move Unpill to the Applications folder first"
            alert.informativeText = "macOS is running this copy from a temporary place, so Unpill can’t open at login from here. Quit, drag Unpill into Applications in the Finder, then open it from there."
            alert.addButton(withTitle: "Quit")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let atLogin = Self.wasOpenedAtLogin()
        NSApp.mainMenu = makeMenu()
        model = Model(startedAtLogin: atLogin)
        // At login Unpill has nothing to show. Opened by hand, it shows its window.
        if !atLogin { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidBecomeActive(_ notification: Notification) {
        model?.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        // Back to running out of sight: no Dock icon while there is no window.
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func addApp(_ sender: Any?) {
        showWindow()
        model.chooseApp()
    }

    @objc func uninstall(_ sender: Any?) {
        showWindow()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Uninstall Unpill?"
        alert.informativeText = "This removes Unpill’s settings and its login item, and moves Unpill to the Trash. Apps that are open with their pill hidden stay that way until you quit them. After that they open the usual way, with the pill."
        let confirm = alert.addButton(withTitle: "Uninstall")
        confirm.hasDestructiveAction = true
        confirm.keyEquivalent = ""
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\r"
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        // Without its autosave name the window no longer writes its position into the settings
        // on the way out, which would bring the settings file back.
        window?.setFrameAutosaveName("")
        window?.close()
        Task {
            await model.removeEverything()
            let bundle = Bundle.main.bundleURL
            do {
                try await NSWorkspace.shared.recycle([bundle])
            } catch {
                // Not ours to move, for example a copy on a read only disk. Show where it is.
                NSWorkspace.shared.activateFileViewerSelecting([bundle])
            }
            NSApp.terminate(nil)
        }
    }

    private func showWindow() {
        if window == nil {
            let hosting = NSHostingController(rootView: ContentView(model: model))
            hosting.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: hosting)
            window.title = "Unpill"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("Main")
            self.window = window
        }
        NSApp.setActivationPolicy(.regular)
        model.refresh()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// macOS marks the launch when it opens a login item. As a second sign, a launch in the first
    /// five minutes of the login session counts too, but only while Unpill is a login item:
    /// otherwise it was opened by hand, and then it shows its window.
    private static func wasOpenedAtLogin() -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let marked = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        return Rules.countsAsLoginLaunch(markedByMacOS: marked,
                                         isLoginItem: SMAppService.mainApp.status == .enabled,
                                         sinceLogin: Procs.consoleLoginDate().map { Date().timeIntervalSince($0) })
    }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Unpill", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Uninstall Unpill…", action: #selector(uninstall(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Unpill", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Unpill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: appMenu, title: "Unpill")

        let file = NSMenu(title: "File")
        file.addItem(withTitle: "Add App…", action: #selector(addApp(_:)), keyEquivalent: "n").target = self
        file.addItem(.separator())
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu: file, title: "File")

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        main.addItem(submenu: windowMenu, title: "Window")
        NSApp.windowsMenu = windowMenu
        return main
    }
}

private extension NSMenu {
    func addItem(submenu: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
