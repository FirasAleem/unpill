# Unpill

A small Mac app for one job: hide the microphone, camera and screen sharing pill in the menu bar,
for the apps you choose. The colored privacy dot stays. The indicator itself is older (a small icon
since macOS 14); macOS 27.3 turned it into the pill.

## How it works

Control Center draws the pill for the app it holds responsible for the use. When launchd starts a
system tool that stays running, and the app runs beneath that tool, Control Center files the use
under "System" and asks for no pill. The dot is drawn by WindowServer and is not affected.

Unpill starts each chosen app as a launchd job: launchd, then `/usr/bin/screen`, then `login`, then
the app. The job files live in `~/Library/Application Support/com.firas.unpill/Jobs` and are loaded for the
current login session only, so nothing is left in `~/Library/LaunchAgents`.

An app on the list that opens the usual way (Dock, Spotlight, its own login item) would get its pill
back. Unpill watches the list of running apps, and when that happens it quits the copy that just
opened and starts it again through the job. It tries at most twice in a minute, then gives up on
that app until the user clicks Try Again or the app is seen running with its pill hidden.

No permissions are needed and no system setting is changed. SIP stays on.

## What you give up for an app on the list

- macOS no longer names the app when it uses the microphone, camera or screen. Control Center
  shows the use as System.
- The pill's microphone mode menu (Standard, Voice Isolation) is gone for that app.
- It is all or nothing per app. macOS decides by who is responsible for the app, not by sensor,
  so the microphone pill cannot be hidden while the camera or screen pill is kept.
- An app opened by a file or a link loses that file or link when Unpill restarts it, unless it is
  set to Only Restart When I Ask.

## Decisions

- Switching an app on or off, or taking it off the list, never quits it. The row offers a Restart
  button instead. Only a copy that has just opened is restarted without asking: when it opens
  while Unpill runs, or at login if it opened in the last two minutes.
- Before an app is quit for a restart, Unpill makes sure it has a program file to start
  afterwards, read from the app's Info.plist on disk. It restarts the copy that was opened, so a
  moved app or a second build of the same app works.
- A copy that already runs with its pill hidden is never quit because a second copy opened.
- Only Restart When I Ask is a choice per app and off by default. macOS hands the file or link to
  the first copy only, and Unpill neither sees it nor could hand it on, so the only safe way is not
  to restart. The choice is read again right before a quit is sent.
- The row shows how an app was opened, which Unpill knows, not whether its pill is on screen.
- Jobs of apps that are switched off or off the list are unloaded and their files deleted as soon
  as no copy runs under them. Until then they stay, because unloading a job kills its app.
- `screen` is the wrapper because it is the one checked with microphone, camera and screen capture.
- The list starts empty. Restarts of FluidVoice pass `FLUID_SIMULATE_LOGIN_LAUNCH=1` so its
  Dashboard window stays closed. That table is the place for other apps with such a switch.
- Job labels and the support folder are named after Unpill's own bundle identifier, so a copy with
  another identifier (a test build) shares nothing with the installed one.
- Uninstall is in the app menu. It leaves apps that are running with their pill hidden alone:
  their jobs stay loaded until they quit, and launchd drops them at logout.
- A release is signed ad hoc and is not notarized. A personal Apple Development identity must
  never sign a release, because the signature carries its owner's Apple ID.
- Unpill has no Dock icon while its window is closed. Opening the app again shows the window.
- Translations are plain `.strings` files, one folder per language under `Localization`, and not
  a String Catalog. A catalog has to be compiled by a tool that only comes with the full Xcode,
  and Unpill has to build with the Command Line Tools alone. English text is the key, kept in
  `Sources/Strings.swift`.
- Unpill ships the languages macOS ships, and no more: in any other language the rest of the Mac
  would be in a different one. System terms and standard menu items are macOS's own, read from its
  string tables. "Pill" is the word for a capsule in most languages, because the word for a pill
  often means the contraceptive one.
- The copyright line is the one in LICENSE, set in Info.plist and not translated. The motto above it
  in the About panel is a text like any other.
- A machine translated file says so in its first lines and in the README, until a native speaker
  has read it.

## Checked on macOS 27.3 (24 December 2026)

- A listed app opened the usual way is restarted, and its screen capture and its camera use are
  each filed as System with no pill.
- Restart from the row, both ways: hide the pill, and bring it back (job unloaded, file removed).
- FluidVoice dictation while running under Unpill: filed as `mic:System`, dot shown, no pill.

- The first login after installing (24 December, 23:50): Unpill opened out of sight, FluidVoice
  was restarted under it two seconds later, and every dictation after that was `mic:System`.

## Checked for 1.1 (25 December 2026)

- Built with only the Command Line Tools, signed ad hoc. No personal strings in the binary.
- A copy with its own identifier, from nothing: empty list, Open at Login registered. A test app
  opened the usual way was taken over and its screen capture was filed as `scr:System`, no pill.
- Uninstall with a hidden app still open (app and its job stay) and with none open: process gone,
  login item, job, support folder and settings file gone, bundle in the Trash. The installed copy
  and FluidVoice were not touched.
- A copy marked as downloaded: `spctl` rejects it, and opening it shows "Unpill" Not Opened with
  Move to Trash and Done. The Open Anyway step in System Settings was not clicked through.

## Checked for 1.2 (25 December 2026)

An audit of the code, with a second reader, found these and they are fixed:

- Remove from List on an app running with its pill hidden killed that app.
- A second copy of an app opening made Unpill quit the copy that was already hidden.
- An app that had been moved was quit and could not be started again, and its row could not be
  removed.
- Opening Unpill by hand within five minutes of login showed no window and could restart apps
  that were in use.
- An app that kept coming back the usual way was bounced again every minute.
- Jobs of apps that were switched off or removed stayed loaded until logout.
- A long list made the window taller than the screen.

`./scripts/e2e.sh` covers the restart rules: eleven checks, all pass on 1.2 and six fail on 1.1.
`./scripts/test.sh` checks the rules themselves (`Sources/Rules.swift`), the saved list, the job
Unpill writes and how an app is read from disk. Each of ten rules was broken on purpose once, and
the tests failed every time.
Remove from List, a missing app's row, a long list and Uninstall were checked by hand in a
throwaway copy's window.

## Checked for 1.3 (25 and 26 December 2026)

A throwaway copy with a test Spanish folder, opened with `-AppleLanguages "(es)"`: the window, the
menus and the About panel showed the Spanish lines, and a line with no translation stayed English.
Opened in English, and in French with no French folder, everything was English. The More button
read "Más para Calculadora" and "More for Calculator", and still shows only its icon.

The Spanish translation that ships (pull request 2): `./scripts/test.sh` passes with it, 286
checks, and a throwaway copy opened in Spanish showed the window and the menus translated with
nothing cut off. The alerts and the About panel were not looked at here; the translator reports
having checked them on a Mac set to Spanish.

Apps that update themselves: the new end to end check fails on the 1.2 code (the new copy keeps
its pill) and passes with the fix. On the release commit `./scripts/e2e.sh` passes all 12 checks.

After the release, the same sequence was replayed with FluidVoice 1.6.16 itself under the
installed 1.3: a second copy opened the usual way beside the hidden one and was left alone, and
about a second after the hidden copy quit, the new one was restarted with its pill hidden. This
was not a real update: no updater replaced the app in between.

## Checked for 1.4 (28 December 2026)

- `./scripts/test.sh`: 304 checks of the rules and translations, 31 of Only Restart When I Ask and
  29 of the row texts and the remove dialog.
- `./scripts/e2e.sh`: 14 checks. The two new ones open the test app with a file (a space and a % in
  its name) and with a link, and find the same process still running with it.
- The remove dialog in a throwaway copy, with FluidVoice running through Unpill: Cancel kept the
  row, Remove from List took it away, and FluidVoice kept running both times. The dialog and the
  window were looked at in English and Spanish.

## Checked for 1.5 (28 December 2026)

- Every new language was translated, then read against the English by a separate reviewer, both
  language models. The reviews corrected several errors of meaning, most often "removing it does
  not require a restart" for "does not restart the app".
- `./scripts/test.sh`: 3,472 checks of the rules and translations, 98 of Only Restart When I Ask
  and 162 of the row texts and the remove dialog. They now cover every folder in `Localization`.
- The window with each possible status, the empty list and the three dialogs were drawn to image
  files in all 35 languages and looked at: nothing is cut off. Arabic and Hebrew were drawn right to
  left by setting `AppleTextDirection` and `NSForceRightToLeftWritingDirection` for the drawing.
- Regional settings find their language: Swiss German gets German, Hong Kong gets Traditional
  Chinese, Portuguese without a country gets the Brazilian one.

## Not checked yet

- The Open Anyway step for a downloaded copy, and the alert that asks to move a copy that macOS
  runs from a temporary place (it needs a copy that passed that step).
- Sandboxed App Store apps, browsers, video call apps and Apple's own apps. That includes Only
  Restart When I Ask with a real browser or editor.
- Any language other than English by a native speaker, apart from the Spanish of 1.3.
- A Mac that is set to Arabic or Hebrew. If only Unpill is set to one of them, the window buttons
  may stay on the left and leave a gap beside the title. macOS places both.
- The menus in the new languages. The About panel was looked at in English, Arabic, Greek and
  Hungarian.
- A real app updating itself under 1.3. The failure was seen once, under 1.2, when FluidVoice
  updated itself to 1.6.16: the new copy opened five seconds before the hidden one quit and kept
  its pill. The fix is checked with the test app and by replaying the sequence with FluidVoice by
  hand, not with an updater. An updater that quits the old copy first was never a problem: the new copy is
  then the only one and is restarted like any app opened the usual way.
- Apps that start through a small launcher program of their own.

## Ideas

- Suggest apps that recently used the microphone, read from Control Center's log.
