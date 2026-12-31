# Boost for Windows

The Mac app, written again for Windows 10 and 11. It has the same screens and the
same rules about what may be closed, paused or deleted. Nothing in this folder is
used by the Mac app, and no file of the Mac app had to change.

<img src="images/memory.png" alt="Boost on Windows: memory, processor, graphics and disk use, a day of memory use, and the biggest apps" width="100%">

<img src="images/disk-overview.png" alt="Boost's Disk Space screen on Windows: what is safe to clean, and a map of AI models, caches, large files and projects" width="100%">

The apps and files in these pictures are made up.

## Building

Nothing to install. The compiler is the one that comes with Windows.

```powershell
powershell -ExecutionPolicy Bypass -File windows\build.ps1     # makes windows\build\Boost.exe
powershell -ExecutionPolicy Bypass -File windows\test.ps1      # all tests
powershell -ExecutionPolicy Bypass -File windows\test.ps1 DiskTests
```

`Boost.exe` is one file and needs no installer. It wants 64-bit Windows with .NET
Framework 4.7.2 or later, which Windows 11 has and Windows 10 has since version 1803.

It is not signed, so Windows SmartScreen will warn about a downloaded copy. One you
built yourself is not stopped.

The tests start small programs of their own and close them again. They work in
folders of their own too, with one exception: a 10-byte file called
`boost-test-recycle-me.txt` goes to your Recycle Bin on each run, because whether
something really arrives there can only be tested by sending it.

## What is the same

- **Memory**: use, processor, graphics, what fills it, a week of history, the biggest
  apps, and one line that says why the PC is slow.
- **Pause and Resume**, **Close** and **Force Quit**, with a list of apps never to touch.
- **Free Memory**, **Left Running**, and **Disk Space** with caches, projects, large
  files, AI models and apps.
- The panel by the clock, six themes, eight colors, light and dark, Glass and Matte,
  Full and Simple.
- The locked Boost Pro screens, which can be hidden in Settings. The note on them says
  that Pro runs on the Mac.

The signs are drawn by Boost itself, because Apple's may only be used on Apple's systems.
The buttons of the window are where Windows has them, at the right.

## What works differently, and why

**Free Memory.** The main README explains why Boost does not do what Mem Reduct does.
Windows has no gentler call than `EmptyWorkingSet`, so what differs is how it is used.
Asking every process at once makes the number drop, but everything is read back a
moment later and the PC is slower for it. Boost

- watches for a second and a half and asks only your own apps that did nothing in that time,
- leaves out the app in front and the ones you keep, each with all its helpers, whatever
  is paused, and Windows itself,
- goes one at a time and waits for Windows to squeeze what came back before the next,
- stops as soon as 32 MB have gone to the page file, and says so,
- measures after a pause, so what an app took straight back is not counted as freed.

It closes nothing and deletes nothing. On the 16 GB PC it was written on, it gave back
between 0.2 and 1.1 GB, depending on what was open and on when it had to stop.

It needs no administrator rights. A switch in Settings, off at first, adds the part that
does: Windows asks each time, and then the file cache shrinks, the pages Windows values
least are let go, and pages that are the same in several places are kept once. Throwing
away everything Windows keeps ready is left out on purpose. That memory counts as
available already, and the PC would only have to read it from the disk again.

**Out of sight.** With its window closed Boost looks every ten seconds instead of every
second, and hands back its own memory first: about 20 MB stay.

**Updates.** As on the Mac, Boost looks for a new version when it opens, when you come back
to it and every five minutes, and installs it while nobody is using Boost. It waits while
its window is open, something is being cleaned or an app is paused, because the restart
would wake that app. Settings, Updates has a switch for looking and one for installing.

Sparkle does not exist for Windows, so this is Boost's own. `docs/windows-update.txt` names
the newest version. Before anything is replaced, the new `Boost.exe` must carry a signature
made with the key that signs the Mac's updates, and must say itself that it is Boost and
that very version. The key is not on GitHub, so somebody who gets into the GitHub account
can neither ship a program of their own nor bring back an old version. If Windows does not
start the new version, the old one is put back.

That is the only connection Boost makes. The request says which version of Boost asks, and
nothing about you or the PC.

**Pause.** Windows does not resume what a program has suspended when that program
ends. So Boost writes down what it is about to pause, and a second copy of it waits
for the first to end and wakes everything. Without that second copy nothing is paused.

**Close** asks each window, as its close button would, so an app can still offer to
save. That includes windows on another virtual desktop. An app without a window cannot
be asked, so Boost asks you first and says so.

**Left Running.** Windows keeps the number of a parent that has ended and may give it
to a new program, so a parent only counts if it is older than its child. What has a
window, a console somebody can see, or is a service is never listed. When Boost cannot
tell, the screen says so and lists nothing.

**Disk Space.** Only caches, and emptying the Recycle Bin, delete for good. The rest
goes to the Recycle Bin. Junctions are not followed, and the real path is checked again
right before each removal.

**Nothing is ticked before you press Choose Safe.** Tools run with npx are one row that
always carries a warning, where the Mac app splits them in two.

## Not there yet

- Crash reports. Errors are written to `%LOCALAPPDATA%\Boost\errors.log` and sent nowhere.
- Temperatures, which Windows only gives to a driver.
- Leftovers of uninstalled apps. Uninstall opens the maker's own uninstaller.
- Pausing apps automatically in the background, and cleaning on a schedule. Switching to a
  paused app may not wake it on Windows, so somebody could find it frozen.
- Languages other than English.

## Not tested yet

It was written and tested on Windows 11. What nobody has tried:

- **A real Windows 10 PC.** Everything it calls is in Windows 10, and the screens were
  drawn with Windows 10's fonts. That is not the same as running it.
- An update from the real address, because there is no Windows release yet. It was tried
  with two real builds, a key made for the test and a feed on the same PC.
- The administrator part of Free Memory on a PC in use. Only a test has run it.
- Emptying the Recycle Bin from Boost, because that would have emptied a real one.
- Windows on ARM, several monitors with different scaling, and running as administrator
  beside other people's sessions.
- Signing out or shutting down while something is paused. If a shutdown is cancelled,
  Boost has already resumed everything and ended, and must be started again.

## Releasing

1. Change `Version` in `windows/src/App/Program.cs`, commit and push to `main`.
2. Push a tag: `git tag windows-v0.2.0`, then `git push origin windows-v0.2.0`.
   `windows-release.yml` tests, builds and publishes `Boost.exe` with its SHA-256. It is
   never marked as the latest release, because those links are for the Mac app.
3. On the Mac that has the signing key, once the release is there:

   ```bash
   swift build                      # once, for Sparkle's sign_update
   bash windows/offer.sh 0.2.0      # checks, signs, writes the feed and commits it
   git push
   ```

Until step 3 is pushed, nobody is offered the version. The Mac app has its own feed and its
own version numbers, and neither step touches them.

## Where things are

| | |
| --- | --- |
| `src/Core` | Decisions without Windows in them: what is a leftover, what is protected, what may be deleted, what to say. |
| `src/System` | Talking to Windows: processes, windows, services, counters, the Recycle Bin. |
| `src/App` | The window, the panel by the clock, and the state behind them. |
| `tests` | Tests, named after what went wrong or must not. |

It is C# 5, because that is what the compiler in Windows understands. That is why there
is no `$"…"` and no `?.`. The gain is that anyone with Windows can build it at once.

`Boost.exe --pictures <folder>` draws every screen with made-up apps, which is how the
pictures above were made. `BOOST_DATA` moves the settings to another folder.
