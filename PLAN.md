# Unpill

A small Mac app for one job: hide the microphone, camera and screen sharing pill that macOS 27.3
added to the menu bar, for the apps you choose. The colored privacy dot stays.

## How it works

Control Center draws the pill for the app it holds responsible for the use. When launchd starts a
system tool that stays running, and the app runs beneath that tool, Control Center files the use
under "System" and asks for no pill. The dot is drawn by WindowServer and is not affected.

Unpill starts each chosen app as a launchd job: launchd, then `/usr/bin/screen`, then `login`, then
the app. The job files live in `~/Library/Application Support/Unpill/Jobs` and are loaded for the
current login session only, so nothing is left in `~/Library/LaunchAgents`.

An app on the list that opens the usual way (Dock, Spotlight, its own login item) would get its pill
back. Unpill watches the list of running apps, and when that happens it quits the copy that just
opened and starts it again through the job. It does this at most twice a minute per app.

No permissions are needed and no system setting is changed. SIP stays on.

## What you give up for an app on the list

- macOS no longer names the app when it uses the microphone, camera or screen. Control Center
  shows the use as System.
- The pill's microphone mode menu (Standard, Voice Isolation) is gone for that app.
- It is all or nothing per app. macOS decides by who is responsible for the app, not by sensor,
  so the microphone pill cannot be hidden while the camera or screen pill is kept.
- An app opened by a file or a link loses that file or link when Unpill restarts it.

## Decisions

- Switching an app on or off never quits it by surprise. The row offers a Restart button instead.
  Only a copy that has just opened is restarted without asking.
- `screen` is the wrapper because it is the one checked with microphone, camera and screen capture.
- FluidVoice is listed on first launch, and restarts of it pass `FLUID_SIMULATE_LOGIN_LAUNCH=1` so
  its Dashboard window stays closed.
- Unpill has no Dock icon while its window is closed. Opening the app again shows the window.

## Checked on macOS 27.3 (24 December 2026)

- A listed app opened the usual way is restarted, and its screen capture and its camera use are
  each filed as System with no pill.
- Restart from the row, both ways: hide the pill, and bring it back (job unloaded, file removed).
- FluidVoice dictation while running under Unpill: filed as `mic:System`, dot shown, no pill.

## Not checked yet

- The first login after installing: Open at Login, and the restart of apps that open themselves
  at login. Detection of a login launch uses the launch event and the login session's start time.
- Sandboxed App Store apps, and apps that update or relaunch themselves.

## Ideas

- Suggest apps that recently used the microphone, read from Control Center's log.
- A per app choice to leave copies opened by a file alone.
