# Unpill

## Commands

- `./build.sh` builds `build/Unpill.app` with `swiftc` (no Xcode project).
- `./build.sh install` also replaces `/Applications/Unpill.app` and opens it.

## Invariants

- Never unload (`launchctl bootout`) a job while the app under it is running. That kills the app
  instead of quitting it. Quit the app first, then unload.
- Only quit an app politely (`terminate()`), never by force. If it stays open it is asking the
  user something, and the row keeps its Restart button.
- Detect launches from `NSWorkspace.runningApplications`, not `didLaunchApplicationNotification`.
  The notification is never sent for apps without a Dock icon.
- The build signs with the Apple Development identity so the Open at Login registration survives
  rebuilds. An ad hoc signature changes with every build.

## Gotchas

- An app keeps its privacy permissions under the wrapper only if its own signature is unchanged.
  A test app that is rebuilt with an ad hoc signature loses its earlier grants.
- Anything started from a terminal or an agent's shell is filed under that parent app, pill
  included. Test through Unpill itself or a launchd job.
- Testing a listed app needs no audio: a silent camera or screen capture shows the same thing.
  In Control Center's log, look for `Active activity attributions changed to ["scr:System"]`.
- `defaults write com.firas.unpill apps` accepts an `arguments` array per app. No interface sets
  it. It exists so a test app can be started in a given mode.
