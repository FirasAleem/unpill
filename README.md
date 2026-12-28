# Unpill

Since macOS 14, the menu bar has shown a small icon next to the privacy dot while an app uses the
microphone, the camera or the screen. macOS 27.3 turned that icon into a larger pill. Unpill hides
that pill for the apps you choose. The small colored privacy dot stays.

<img src="docs/window.png" width="480" alt="The Unpill window: a list of apps with a switch each, and an Open at Login switch">

It is a proof of concept that turned into a small app. It relies on behavior Apple does not
document, so any macOS update could break it.

## Before you use it

The pill is macOS telling you which app is using your microphone, camera or screen. Hiding it has
a cost, and you should know it before you add an app:

- macOS no longer names that app. Control Center lists the use as "System".
- You still get a sign that something is in use: the orange dot for the microphone, the purple dot
  for screen capture, and the green light beside a built in camera. You just can't see who.
- The microphone mode menu (Voice Isolation and so on) lives in the pill, so it is gone for that
  app.
- It is all or nothing per app. You can't hide the microphone pill and keep the camera pill.

Only add apps you already trust with the microphone, camera or screen. Unpill does not give any
app new access. Every app keeps exactly the permissions it had.

## Install

Unpill needs macOS 27.3 or later on an Apple silicon Mac.

### Download

Unpill is not notarized by Apple, because that needs a paid developer membership. So macOS blocks
it the first time and you have to allow it once by hand.

1. Download `Unpill-1.5.zip` from the [latest release](https://github.com/FirasAleem/unpill/releases/latest)
   and open the zip.
2. Drag Unpill into your Applications folder.
3. Open Unpill. macOS says "Unpill" Not Opened, because Apple could not verify it. Click Done.
4. Open System Settings, go to Privacy & Security and scroll down to Security. Next to the message
   about Unpill, click Open Anyway, then confirm with your password or Touch ID.

After that it opens like any other app.

### Build it yourself

If you would rather not run a download that Apple has not checked, build it from this source. A
copy built on your own Mac opens without the block.

```sh
xcode-select --install   # once, if you don't have Apple's Command Line Tools
git clone https://github.com/FirasAleem/unpill.git
cd unpill
./build.sh install
```

That builds the app, copies it to Applications and opens it. Full Xcode is not needed.

## Using it

1. Click Add App and choose the app.
2. If the app is already open, click Restart in its row. Unpill never quits an app without you
   asking, with one exception described below.
3. Close the window. Unpill keeps running out of sight, with no Dock icon and no menu bar icon.
   Open the app again to get the window back.

The status under an app’s name describes how it opened, not whether it is currently using the
microphone, camera, or screen. “Running through Unpill” and “Opened normally” are launch states.

To restore the usual indicators, switch the app off and click Restart when you are ready, or quit
and reopen it normally. Remove from List stops managing future launches and does not request a
restart. If a copy is still running through Unpill, the removal dialog explains how to restore
its normal attribution before you decide.

Unpill turns on Open at Login the first time you open it, because it only works while it is
running. You can switch that off in the window.

The one exception: when an app on the list opens the usual way (from the Dock, Spotlight or its
own login item), its pill would come back. So Unpill quits that copy right as it opens and starts
it again without the pill. This takes about a second. Unpill only does this to a copy that has just
opened. An app you have been using is never restarted without you clicking Restart.

The same happens when an app updates itself and comes back the usual way: Unpill restarts the new
version once, so its pill stays hidden.

If you don't want that for an app, choose Only Restart When I Ask in the **…** menu of its row.
Unpill then never restarts it by itself. This is meant for browsers and document apps, which would
otherwise lose the file or link they were opened with.

## How it works

Control Center draws the pill for the app it holds responsible for the use. If launchd starts a
system tool that stays running, and the app runs beneath that tool, Control Center files the use
under "System" and never asks the menu bar for a pill. The dot is drawn somewhere else and is not
affected.

Unpill starts each app on its list as a launchd job that runs `/usr/bin/screen`, which starts the
app. That is all it does. It does not modify the apps, does not change any system setting, needs
no permissions of its own, makes no network connections, and System Integrity Protection stays on.

The jobs are loaded for the current login session only. Their files live in
`~/Library/Application Support/com.firas.unpill`, and nothing is put in `~/Library/LaunchAgents`.

Side effects of running under `screen`: each hidden app shows up as a terminal session in tools
like `who`, and it gets a few extra environment variables (`TERM`, `TERMCAP`, `STY` and `WINDOW`).
Unpill starts the app's program file directly, so environment variables an app declares for
itself in its Info.plist (`LSEnvironment`) are not set.

## Limits

- An automatic restart cannot replay the document or URL that launched an app. For browsers or
  document editors, use the app’s **… › Only Restart When I Ask**. Unpill then leaves ordinary
  opens, login launches, and app updates alone. Files and links reach the app without an Unpill
  restart. The Restart button is still available when you choose; save your work first.
  This is off by default and does not change existing apps, including FluidVoice. If a quit
  has already been requested when you turn this on, the app reopens normally; an already
  interrupted file or link cannot be recovered.
- An app that normally starts hidden at login may show its window, because Unpill restarts it.
- If an app refuses to quit, for example because it has unsaved work, Unpill leaves it alone and
  the row keeps its Restart button.
- If an app keeps coming back the usual way, or can't be started under `screen` at all, Unpill
  gives up after at most two tries and says so in the row. It then leaves that app alone until you
  click Try Again.
- If a second copy of an app opens while one is already running with its pill hidden, Unpill
  leaves both alone. The second copy shows its pill. If the hidden copy then quits while the
  second one is less than two minutes old, as happens when an app updates itself, Unpill restarts
  the second copy without the pill.
- If you move an app, Unpill finds it again. If you delete it, its row says so and you can take it
  off the list.
- None of this is documented by Apple. A macOS update can change it at any time.

## What has been tested

On macOS 27.3 (26C62) on an Apple silicon MacBook Pro, with System Integrity Protection on,
unless a line says otherwise.

- Microphone: FluidVoice 1.6.15. Dictation shows the orange dot and no pill, also after a restart
  of the Mac with both apps opening at login.
- Camera and screen capture: a small test app that does nothing else. Each is filed as System
  with no pill.
- Reported by a user ([issue 1](https://github.com/FirasAleem/unpill/issues/1)): DockView 2,
  which records the screen for its Dock previews, on a Mac mini M4 with macOS 27.3.1 (26C91).
  Only the purple dot shows and the previews keep working.
- Install from nothing, uninstall while a hidden app was open and while none was, and the block
  macOS shows for a downloaded copy.
- The rules Unpill follows, with `./scripts/test.sh`: when it may restart an app, when it gives
  up, which jobs it may unload, what it accepts on its list and what it will start. It takes a
  few seconds, needs no Xcode and starts no apps.
- The same rules against real processes, with `./scripts/e2e.sh`. It runs a throwaway copy of Unpill and a test app
  that uses no microphone, camera or screen, and checks that an app opened the usual way is
  restarted, a second copy and a moved app are handled, a new copy that opens before the hidden
  one quits (an app updating itself) is hidden again, a helper the app starts outlives it, an
  app that keeps coming back is given up on, switching off or removing an app leaves it
  running and cleans up once it quits, and an app set to Only Restart When I Ask keeps the file
  or link it was opened with.

Not tested: browsers, video call apps, sandboxed App Store apps and Apple's own apps. They may
work. If you try one, an issue with the result is welcome. The fix for apps that update
themselves is checked with the test app, not yet with a real update. Only Restart When I Ask is
checked with the test app too, not with a real browser or editor.

## Uninstall

Choose Uninstall Unpill from the Unpill menu. It removes the login item, the launchd jobs, the
settings and the support folder, and moves Unpill to the Trash.

Apps that are open with their pill hidden stay that way until you quit them. After that they open
the usual way, with the pill. The launchd job of such an app stays loaded, doing nothing, until
you log out.

## Translating

Unpill follows the language of your Mac. It is in English and in the other languages macOS comes
in: Arabic, Catalan, Chinese (Simplified and Traditional), Croatian, Czech, Danish, Dutch, Finnish,
French, German, Greek, Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Korean, Malay,
Norwegian, Polish, Portuguese (Brazil and Portugal), Romanian, Russian, Slovak, Slovenian, Spanish,
Swedish, Thai, Turkish, Ukrainian and Vietnamese.

Spanish was translated by a person, apart from a few newer lines. All the others are machine
translated, with macOS's own names for things like Control Center, and no native speaker has
checked them yet. If something reads wrong in your language, an issue or a pull request is very
welcome. A language is one folder with two small text files, and needs no Xcode. The steps are in
[Localization/README.md](Localization/README.md).

## Credits

- [Disbar](https://github.com/stuible/disbar) by stuible is where this started. Disbar hides the
  Protection Override Live Activity, and Unpill grew out of the thread there about the microphone
  pill ([issue 18](https://github.com/stuible/disbar/issues/18)). No code is shared between the two.
- [trhuxtonr](https://github.com/trhuxtonr) described the `screen` trick in that thread, for the
  screen recording pill of DockView, and notes it was used before that for DisplayLink Manager.
  The Spanish translation of 1.3 is theirs too. The few lines added since are not.

## License

MIT. See [LICENSE](LICENSE).
