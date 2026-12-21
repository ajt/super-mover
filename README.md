# Super Mover

A rule-based file organizer for macOS. Point it at folders such as Downloads or Desktop, describe what should happen to the files that land there, and it keeps them tidy in the background.

- **Rules per folder.** Each watched folder has an ordered list of rules. For each file, the first enabled rule that matches runs.
- **Conditions** on name, extension, kind, size, dates, tags and download source.
- **Actions**: move, copy, rename, sort into subfolders, add or remove tags, move to Trash, run a shell script, or show a notification.
- **Preview** shows what the rules would do before anything is touched.
- **Activity** lists what was done and anything that failed.
- Runs from the Dock, the menu bar, both, or neither.

## Install

Download `SuperMover-<version>.dmg` from the [latest release](https://github.com/ajt/super-mover/releases/latest), open it, and drag Super Mover to Applications.

The app is signed with a Developer ID and notarized by Apple. It needs macOS 14 or later and runs on both Apple silicon and Intel Macs.

## Updates

Super Mover checks this repository's releases about once a day and offers to install any newer version. Choose **Check for Updates…** from the Super Mover menu or the menu bar icon to check straight away, or turn the daily check off in Settings.

Versions before 0.2.0 don't update themselves; install 0.2.0 or later by hand once.

Updates are handled by [Sparkle](https://sparkle-project.org). The update feed and each download are verified against a signing key built into the app before anything is installed.

## Build from source

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
swift test                 # run the rule engine's tests
xcodegen generate          # create SuperMover.xcodeproj
xcodebuild -project SuperMover.xcodeproj -scheme SuperMover build
```

The rule engine is the Swift package `SuperMoverCore` in `Sources`; the app is in `App`.

### Publishing a release

`scripts/release.sh [patch|minor|major]` bumps the version, builds and signs a universal app, notarizes a disk image, writes the signed update feed, and publishes both to a GitHub release. It needs a Developer ID Application certificate, a `notarytool` keychain profile named in `NOTARY_PROFILE` (or in an untracked `.release.env`), and the Sparkle signing key in the login keychain.

To publish from a fork, create a key with Sparkle's `generate_keys`, then set `SUPublicEDKey` and `SUFeedURL` in `project.yml` and `REPO_URL` in `scripts/release.sh`.
