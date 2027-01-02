# Releasing Boost

The Mac and the Windows version are released on one page. Usually both get the same
version number. To release only one, leave the version of the other as it is: its
file from that version goes on the new page again, so links to the latest release
keep working. Then run only the script of the app that changed in step 4. GitHub Actions builds and publishes both files. Then the
maintainer signs them on their own Mac and adds them to the two update feeds,
which is what makes installed copies offer the update.

## Steps

1. Set the new version in `VERSION` in `Scripts/build.sh` and in `Version` in
   `windows/src/App/Program.cs`. Commit and push to `main`.
2. Tag and push the tag:

   ```bash
   git tag v1.9.0
   git push origin v1.9.0
   ```

   `.github/workflows/release.yml` checks that the newer of the two versions matches the tag, runs
   the tests of what is new, and publishes `Boost.zip` and `Boost.exe`, or nothing if
   either fails. Running the workflow by hand does the same without publishing.
3. Write what is new above the notes that are there. Keep the part about which
   file to download, and the two SHA-256 lines, which the next step reads.
4. Add the release to both update feeds:

   ```bash
   swift build                      # once, so Sparkle's tools are in .build/artifacts
   ./Scripts/appcast.sh 1.9.0
   bash windows/offer.sh 1.9.0
   git push
   ```

   Each script downloads its published file, checks it against the SHA-256 in the
   release notes, checks that the app is 1.9.0 and carries our public key, signs
   it with the EdDSA key from your login Keychain, and commits the feed:
   `docs/appcast.xml` for the Mac and `docs/windows-update.txt` for Windows. The
   first time, macOS asks whether `sign_update` may use the key. Choose Always Allow.
5. GitHub Pages republishes `docs/` within a minute or two. Check that
   <https://kernel-hunter.github.io/boost/appcast.xml> and
   <https://kernel-hunter.github.io/boost/windows-update.txt> have the new version.
6. Update the Homebrew cask in `Kernel-Hunter/homebrew-boost` with the new
   version and the SHA-256 of `Boost.zip`.

Until step 4 is pushed, nobody is offered the update, so forgetting it only
means people update later.

## How updates work

Boost uses [Sparkle](https://sparkle-project.org) 2, pinned in
`Package.swift`. The app reads `SUFeedURL` (the appcast above) and
`SUPublicEDKey` from its Info.plist, both set in `Scripts/build.sh`.

- **Boost checks when it opens, when you switch back to it, and every five minutes.**
  `SUEnableAutomaticChecks` is on. A person can turn it off in Settings, and
  "Check for Updates…" in the Boost menu works at any time.
- **Updates install by themselves, unless the person turns that off.**
  `SUAutomaticallyUpdate` is on from 1.8.6 on. An update goes in while Boost is
  not in use, and Boost comes back in the menu bar. With the window open, the
  sidebar says that a version is ready. With "Install updates by itself" off in
  Settings, nothing is installed without a click. A choice made before stays.
- **Every update must be signed with our EdDSA key.** The app refuses a zip
  whose signature does not match the public key it shipped with, before it
  replaces anything.

## The signing key

The private key lives in the maintainer's login Keychain, where Sparkle's
`generate_keys` put it. It is deliberately not a GitHub secret: whoever holds
it can push an update to every Boost user, so it stays on one machine. Keep an
offline backup (`generate_keys -x <file>`). If the Keychain is unavailable,
`SPARKLE_KEY_FILE=<that file> ./Scripts/appcast.sh <version>` signs with the
backup instead.

If the key is ever lost, installed copies can no longer be updated through
Sparkle, and everyone would have to download a new build by hand once.

## Why ad-hoc signed builds can update each other

Release builds come from CI, which has no signing identity, so they are
ad-hoc signed and not notarized. An ad-hoc signature's designated requirement
is the build's own hash, so no two builds ever "match" in the code signing
sense.

Sparkle 2 still accepts these updates, and this was tested end to end. In
`SUUpdateValidator.m` an app bundle update passes if either the EdDSA
signature checks out against the old app's `SUPublicEDKey`, or the new app's
code signature matches the old one. EdDSA passes here. Sparkle then also
requires the new app's own code signature to be valid, which is why
`build.sh` signs Sparkle's helpers, then the framework, then the app, inside
out. A broken signature anywhere in the bundle would make every update fail.

Sparkle removes the quarantine flag from what it installs, so an update does
not trigger Gatekeeper the way a first download does.
