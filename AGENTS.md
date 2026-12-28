# Unpill

## Commands

- `./build.sh` builds `build/Unpill.app` with `swiftc` (no Xcode project).
- `./build.sh install` also replaces `/Applications/Unpill.app` and opens it.
- `./build.sh release` signs ad hoc and writes `build/Unpill-<version>.zip` for a download.
- `./scripts/test.sh` runs the unit tests in `Tests/main.swift` (a few seconds). Decisions live
  in `Sources/Rules.swift` as functions of their arguments so they can be tested: put a new
  decision there, with a test, and keep `Model.swift` to carrying them out. The script lists the
  source files it compiles. It also runs `Tests/ManualRestarts` (`Sources/RestartPermission.swift`)
  and `Tests/RowPresentation` (`Sources/RowPresentation.swift`), each compiled on its own.
- Text the user sees is a case of `Strings` in `Sources/Strings.swift`, with the same line in
  `Localization/en.lproj/Localizable.strings`. The unit tests fail if the two differ, if another
  language is incomplete, or if a text is written straight into the interface code.
  `Localization/README.md` has the steps.
- `./scripts/e2e.sh` runs the end to end checks (about three minutes). It uses a throwaway copy
  of Unpill under its own identifier and a test app with no microphone, camera or screen use, so
  an installed Unpill is not touched. Run it after any change to `Model.swift` or `Launcher.swift`.

## Invariants

- Never unload (`launchctl bootout`) a job while the app under it is running. That kills the app
  instead of quitting it. Quit the app first, then unload.
- Only quit an app politely (`terminate()`), never by force. If it stays open it is asking the
  user something, and the row keeps its Restart button.
- Never quit an app before knowing what will be started in its place, and never quit a copy that
  already runs under Unpill because another copy opened.
- Every automatic restart asks `ManagedApp.allowsAutomaticRestarts`, not `enabled`, or an app set to
  Only Restart When I Ask loses the file or link it was opened with.
- Only a copy that has just opened is restarted without the user asking. That includes the copy
  an app leaves behind when it updates itself: it opened beside the hidden one, was left alone,
  and is restarted once the hidden one has quit (`Model.leftAlone`, `Rules.takesOverFromQuitCopy`).
- Detect launches from `NSWorkspace.runningApplications`, not `didLaunchApplicationNotification`.
  The notification is never sent for apps without a Dock icon.
- A local build signs with the Apple Development identity if the Mac has one, so the Open at Login
  registration survives rebuilds. A release is always ad hoc: a personal identity carries its
  owner's Apple ID in the signature, so never publish a binary signed with one.
- Everything Unpill leaves outside its bundle is named after its bundle identifier (job labels,
  the support folder, the settings). Uninstall has to remove all of it. If you add a new place,
  add it to `Model.removeEverything()` too.

## Gotchas

- An app keeps its privacy permissions under the wrapper only if its own signature is unchanged.
  A test app that is rebuilt with an ad hoc signature loses its earlier grants.
- Anything started from a terminal or an agent's shell is filed under that parent app, pill
  included. Test through Unpill itself or a launchd job.
- Testing a listed app needs no audio: a silent camera or screen capture shows the same thing.
  In Control Center's log, look for `Active activity attributions changed to ["scr:System"]`.
- To test without touching an installed copy, give a built copy another bundle identifier and
  sign it again ad hoc. It then has its own settings, jobs and login item.
- Removing the settings domain leaves an empty file that macOS writes about two seconds after the
  app quits. That is why uninstall deletes the file from a small shell command after it has gone.
- Unpill brings its window to the front when it is opened by hand, also under `open -g`. A test
  copy that someone else's screen should not notice is started with `--args -startHidden YES`.
- To see one language without changing the Mac's: `open build/Unpill.app --args -AppleLanguages "(es)"`.
  For Arabic and Hebrew add `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`, or
  the window stays laid out from left to right.
- A changed or new English text changes its key, so it needs all 35 languages in the same commit.
- `open` hands its own environment to the app it opens. A test app that reopens itself from under
  `screen` must drop `STY` first, or the new copy looks as if Unpill had started it.
- When an app quits, the change to `runningApplications` often no longer says which app it was
  (the old entry has no bundle identifier). So Unpill remembers which apps to look at again and
  only takes "something quit" from the change.
- `sh` has no local variables. A helper in `scripts/e2e.sh` that reuses a caller's loop variable
  changes it for the caller (this once made `hidden_probe` return the `screen` session's pid).
- `Bundle(path:)` keeps an app's Info.plist for as long as Unpill runs. Read it from disk
  (`Launcher.bundleID(in:)`, `Launcher.executable(in:)`) so an updated or moved app is seen.
