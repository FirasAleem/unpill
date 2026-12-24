# Changelog

## 1.1 (25 December 2026)

First version meant for other people.

- The list starts empty. FluidVoice is no longer added on first launch.
- Uninstall Unpill in the app menu removes the login item, the launchd jobs, the settings and the
  support folder, and moves Unpill to the Trash.
- Job labels and the support folder are named after the bundle identifier. The folder moved from
  `Application Support/Unpill` to `Application Support/com.firas.unpill`.
- A copy that macOS runs from a temporary place asks to be moved to Applications first.
- Needs macOS 27.3, the first version with the pill.
- `./build.sh release` makes the ad hoc signed zip for a download. README and MIT license added.

## 1.0.1 (24 December 2026)

- The picture in the window shows all three pills (camera, microphone, screen sharing), each as
  icon and dot, with an arrow to the dot that is left on its own.
- The footer says what stays visible for a built in camera: its green light, not a menu bar dot.
- `./build.sh install` waits for the old copy to quit before opening the new one.

## 1.0 (24 December 2026)

- First version. Pick apps, and Unpill keeps their microphone, camera and screen sharing pill out
  of the menu bar by starting them through a launchd job.
- Restarts a listed app that opens the usual way, right as it opens.
- Restart button per app to apply or undo the change, Open at Login, and FluidVoice listed on
  first launch.
