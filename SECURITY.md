# Security

Boost signals other processes and reads the process table. That is a lot of
reach for a utility, so this page states exactly what it does with it. If
something here does not match the code, that is a bug — please report it.

## Reporting a vulnerability

Use GitHub's **private vulnerability reporting** — the *Report a vulnerability*
button under the Security tab. It goes straight to the maintainer and stays
private until there is a fix.

Please don't open a public issue for anything exploitable.

Expect a reply within a week. There is no bounty — this is a solo project.

## What Boost can do to your machine

| Capability | Why it needs it | Scope |
| --- | --- | --- |
| `SIGSTOP` / `SIGCONT` | Pause and resume | Processes you own, never the guard list |
| `SIGTERM` / `SIGKILL` | Close and Force Quit | Same |
| `sysctl(KERN_PROC_ALL)` | Read the process table | Read-only, no privileges needed |
| `proc_pid_rusage` | Per-process memory and CPU | Read-only; fails for root-owned processes, which is why they show `—` |
| Accessibility (optional) | See whether an app still has a window open, for "close button quits the app" and after you click Close | Read-only: how many windows, and whether each is minimized. Needs your permission |
| Admin password (optional) | `/usr/sbin/purge` | Off by default. See below |

It does **not** read window contents, keystrokes or files, and it does not track
how you use it. It makes two kinds of connection: the update check and crash
reports, both described below. Each has a switch in Settings.

## Update checks

Boost updates itself with [Sparkle](https://sparkle-project.org) 2, pinned to
an exact version in `Package.swift`.

- **What is sent.** One HTTPS GET for
  `https://kernel-hunter.github.io/boost/appcast.xml`, a small file listing the
  latest version. No identifiers, no system profile (`SUEnableSystemProfiling`
  is never set). Like any request it carries your IP address and a User-Agent
  with Boost's and Sparkle's version numbers. If you install an update, the zip
  is downloaded from GitHub Releases.
- **When.** When Boost opens, when you switch back to it, and every five minutes. If a newer version
  exists, Boost downloads it and says so in its sidebar.
- **How to turn it off.** Settings, Updates, "Check for updates
  automatically".
- **What gets installed.** New versions of Boost, by themselves, while you are
  not using it. That is the default from 1.8.6 on. Turn off "Install updates by itself" in
  Settings, Updates, and nothing goes in without your click. Every update zip must carry an
  EdDSA signature that matches the public key built into the app
  (`SUPublicEDKey`), or Sparkle refuses it before replacing anything. The
  private key never leaves the maintainer's Mac and is not stored in GitHub, so
  a compromised GitHub account alone cannot ship an update. Details in
  `docs/releasing.md`.

## Crash reports

When Boost crashes or freezes, it sends a short report the next time it opens, so
the fault can be fixed. From version 1.9.1 it also reports a figure that cannot be
true, such as more memory in use than the Mac has, with those figures. Boost says so on its first screen, and sends nothing
before that message has been shown.

- **What is sent.** What broke (the crash reason and the functions involved; for a
  freeze how long, on which screen and, from version 1.9.2, in which functions),
  Boost's version, the macOS version and the Mac's model. No name, no file, no
  list of apps, and nothing that ties two reports to the same Mac. The home
  folder's name is taken out before sending, and the service takes out email
  addresses before it keeps anything.
- **On Windows**, from version 1.9.0, the same after a crash, a freeze or a figure that
  cannot be true, such as more memory in use than the PC has. It sends the functions
  involved or those figures, Boost's version, the Windows version, the amount of memory
  and the number of processors. The words of an error are left out, because they can
  hold a path.
- **Where.** One HTTPS POST to a small service run by the maintainer on
  Cloudflare. Like any request it carries your IP address. The service uses it for
  a moment to limit floods and does not store it. Faults are kept for 180 days.
- **How to turn it off.** Settings, "Report faults by itself".

## The guard list

`Guard` in `Sources/BoostKit/Models.swift` is a hard-coded set of processes that
can never be closed or paused — WindowServer, Dock, Finder, loginwindow,
launchd and friends. Signalling any of them takes the desktop down with it.

It is not configurable, not overridable from the UI, and covered by tests. If
you are adding to it, add the test too.

## The admin password prompt

One optional feature asks for your password: **Purge disk cache**, which runs
`/usr/sbin/purge` as root through `osascript`. It is **off by default** and
should generally stay that way — it throws away macOS's disk cache, which makes
"free memory" look higher and the machine briefly slower, because everything it
discarded has to be read from disk again.

Nothing else in Boost runs as root, and the command string is a literal with no
interpolation.

## Accessibility access

Used in two places, and only if you give the permission:

- "Close button quits the app" needs to know whether an app still has windows open.
- When you click Close and the app is still running a moment later, Boost looks
  whether it shows a window. An app that does is asking you something, such as
  whether to save, and is left alone. One that shows none is ended.

Boost reads how many windows there are and whether each is minimized, not titles
and not contents. Without the permission, the first does not work and the second
never ends an app by force.

## Code signing

Release builds are ad-hoc signed by CI and are not notarized, because
notarizing needs a paid Apple Developer account. Builds you make yourself are
signed with a local self-signed certificate if you created one (see
`docs/codesigning.md`), which is why a build of your own will ask for
Accessibility access again the first time. Updates are verified with Sparkle's
EdDSA signature, not with Apple code signing, as described above.

Verify a release before trusting it:

```bash
shasum -a 256 Boost.zip        # compare with the SHA-256 in the release notes
codesign --verify --deep --strict /Applications/Boost.app
```

`spctl` will reject a release build, because it is not notarized. That is
expected and is not a sign of tampering.

## Scope

In scope: privilege escalation, signalling processes outside the documented
rules, anything that gets Boost to touch a guarded process, code execution via
the keep-list file or any other input.

Out of scope: the fact that Boost can close your apps — that is the point.
