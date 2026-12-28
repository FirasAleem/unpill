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
            alert.messageText = Strings.moveFirst.text
            alert.informativeText = Strings.moveFirstDetail.text
            alert.addButton(withTitle: Strings.quit.text)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let atLogin = Self.wasOpenedAtLogin()
        NSApp.mainMenu = makeMenu()
        model = Model(startedAtLogin: atLogin)
        // At login Unpill has nothing to show. Opened by hand, it shows its window. The end to end
        // checks pass `-startHidden YES`, so their copy never takes the screen from whoever is
        // using the Mac.
        if !atLogin && !UserDefaults.standard.bool(forKey: "startHidden") { showWindow() }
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

    /// The standard panel, with the motto between the version and the copyright line. The
    /// copyright line comes from Info.plist and is the same in every language.
    @objc func showAbout(_ sender: Any?) {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let motto = NSAttributedString(string: Strings.motto.text, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centered,
        ])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: motto])
    }

    @objc func addApp(_ sender: Any?) {
        showWindow()
        model.chooseApp()
    }

    @objc func uninstall(_ sender: Any?) {
        showWindow()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = Strings.uninstallQuestion.text
        alert.informativeText = Strings.uninstallDetail.text
        let confirm = alert.addButton(withTitle: Strings.uninstall.text)
        confirm.hasDestructiveAction = true
        confirm.keyEquivalent = ""
        alert.addButton(withTitle: Strings.cancel.text).keyEquivalent = "\r"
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
        appMenu.addItem(withTitle: Strings.aboutUnpill.text, action: #selector(showAbout(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: Strings.uninstallUnpill.text, action: #selector(uninstall(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: Strings.hideUnpill.text, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(withTitle: Strings.hideOthers.text, action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: Strings.showAll.text, action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: Strings.quitUnpill.text, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: appMenu, title: "Unpill")

        let file = NSMenu(title: Strings.file.text)
        file.addItem(withTitle: Strings.addApp.text, action: #selector(addApp(_:)), keyEquivalent: "n").target = self
        file.addItem(.separator())
        file.addItem(withTitle: Strings.closeWindow.text, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu: file, title: Strings.file.text)

        let windowMenu = NSMenu(title: Strings.window.text)
        windowMenu.addItem(withTitle: Strings.minimize.text, action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        main.addItem(submenu: windowMenu, title: Strings.window.text)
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
