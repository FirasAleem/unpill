# Changelog

## Unreleased

- About Unpill shows the copyright line, © 2026 Firas A. MIT License, under the motto.
- A translation is one text file instead of two.

## 1.5 (28 December 2026)

- Unpill now comes in every language macOS does: 33 more, next to English and Spanish. Regional
  versions such as Canadian French use the main one. The new ones are machine translated with
  macOS's own names for things, and no native speaker has checked them yet. Corrections are welcome.
- In Arabic and Hebrew the window runs from right to left, and the arrows in the picture at the top
  now do too.
- The note about browsers and document apps says where Only Restart When I Ask is: behind the …
  button in the list. "In its menu" could be read as the menu of the browser itself.
- The dialog for removing an app says plainly that removing it won't restart the app.

## 1.4 (28 December 2026)

- Only Restart When I Ask, in the menu of an app's row. An automatic restart loses the file or link
  an app was opened with. With this on, Unpill leaves that app alone when it opens, at login and
  after an update, and only its Restart button restarts it. It is off by default, and apps already
  on your list behave as before.
- Removing an app that still runs through Unpill now asks first, and says how to get the app's
  name and microphone modes back: quit it and open it normally. Other apps are still removed with
  one click.
- The row says how an app was opened, Running through Unpill or Opened normally, instead of Pill
  hidden or Pill showing. Unpill knows the first, not whether a pill is on screen right now. While
  it doesn't know yet, the row says so instead of Not open.
- The new lines are in Spanish too, but no native speaker has read them yet.
- The end to end checks open the test app with a real file and a real link, and check that the
  process that got them keeps running. They also only ever stop processes they started.

## 1.3 (26 December 2026)

- Spanish, translated by [trhuxtonr](https://github.com/trhuxtonr). Unpill follows the language
  of the Mac.
- An app that updates itself keeps its pill hidden. Some apps open the new version a few seconds
  before the old one quits (FluidVoice did, updating to 1.6.16). Unpill left the new copy alone
  because a hidden copy was still running, and never looked again, so the pill was back until
  the next restart of the app. It now restarts the new copy once the hidden one has gone, if the
  new copy is less than two minutes old.
- A copy that is left alone beside a hidden one no longer uses up one of the two restarts an app
  gets per minute.
- Unpill can be translated. All of its text is in `Sources/Strings.swift`, and each language is a
  folder of plain `.strings` files under `Localization`, which the build copies into the app.
  `Localization/README.md` has the steps for adding one.
- `./scripts/test.sh` checks that every language has every text, that none is empty, that a text
  which names an app still does, and that no text is written straight into the interface code.
- The More button of a row is named after its app for VoiceOver, for example "More for Notes".
  Before, it was read as "More" alone.
- The end to end checks start their copy of Unpill without its window (`-startHidden YES`), so
  they no longer take the screen from whoever is using the Mac.
- The end to end checks cover the update case, and now watch the hidden app itself. Before, a
  helper in the script handed back the `screen` session above it.
- README: a user's test report for DockView 2 on macOS 27.3.1.

## 1.2 (25 December 2026)

Fixes from an audit of the code. No new features.

- Remove from List no longer kills an app that is running with its pill hidden. It stays as it
  is until you quit it.
- A second copy of an app opening no longer makes Unpill quit the copy that is already hidden.
- A moved app is found again and restarted from where it is now. Before, it was quit and not
  started again. A deleted app's row can now be taken off the list.
- Unpill checks that it has something to start before it quits an app.
- At login, only apps that opened in the last two minutes are restarted. Opening Unpill by hand
  shortly after login now shows its window.
- An app that keeps coming back the usual way is left alone after at most two tries, until you
  click Try Again. Before, it was bounced again every minute.
- Jobs of apps that are switched off or removed are unloaded and deleted once the app has quit.
- A list of more than eight apps scrolls instead of growing past the screen.
- The Open at Login switch shows what macOS actually has, and says so when macOS did not accept
  a change.
- Only identifiers made of letters, digits, dots, hyphens and underscores are accepted for an app.
- The hidden `arguments` setting is gone.
- `./build.sh install` no longer waits forever if Unpill will not quit.
- `./scripts/e2e.sh` checks the restart rules end to end.
- `./scripts/test.sh` runs unit tests for the rules, which now live in `Sources/Rules.swift`.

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
