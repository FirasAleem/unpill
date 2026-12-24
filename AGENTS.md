# Unpill

## Commands

- `./build.sh` builds `build/Unpill.app` with `swiftc` (no Xcode project).
- `./build.sh install` also replaces `/Applications/Unpill.app` and opens it.
- `./build.sh release` signs ad hoc and writes `build/Unpill-<version>.zip` for a download.

## Invariants

- Never unload (`launchctl bootout`) a job while the app under it is running. That kills the app
  instead of quitting it. Quit the app first, then unload.
- Only quit an app politely (`terminate()`), never by force. If it stays open it is asking the
  user something, and the row keeps its Restart button.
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
- `defaults write com.firas.unpill apps` accepts an `arguments` array per app. No interface sets
  it. It exists so a test app can be started in a given mode.
