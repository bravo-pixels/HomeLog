# HomeLog

A native macOS app for keeping track of home maintenance: your home's
systems (HVAC, plumbing, roof…), the items and services in each, recurring
tasks, service records, spending and contractors.

![The HomeLog Dashboard](docs/images/dashboard.png)

<details>
<summary>▶︎ Show a 40-second tour</summary>

![A 40-second tour: checking off a task, a system and an item, search, and Spending](docs/images/tour.gif)

</details>

- **Local only.** Your data is one SQLite file in a folder you choose, with
  attachments next to it. HomeLog makes no network connections and collects
  nothing.
- **Sync-friendly.** Put that folder in iCloud Drive or Dropbox to use the
  same data on another Mac (one at a time — see below).
- **Apple Reminders.** Optionally adds upcoming tasks and due services to a
  "HomeLog" list in Reminders; checking a task off there completes it in
  HomeLog.

Requires macOS 14 or later. See the [User Guide](docs/user-guide.md) for
how to use it.

## Building

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
cd App
xcodegen generate
open HomeLog.xcodeproj
```

Then build and run (⌘R). The `.xcodeproj` is generated from
`App/project.yml` and isn't checked in — edit `project.yml`, not the
project, Info.plist or entitlements. Builds are signed to run locally, so no
developer account is needed.

The core library (schema, models, recurrence, database safety layer) is a
plain Swift package that builds and tests without Xcode:

```sh
swift build
swift test
```

### Scripts

- `Scripts/dev-launch.sh` — runs all tests, builds the Debug app
  ("HomeLog Dev", a separate app with its own data and settings) and opens it.
- `Scripts/install-to-applications.sh` — builds committed code in Release
  and installs it to `/Applications/HomeLog.app`.
- `Scripts/notarize.sh` — builds a Developer ID–signed, notarized and
  stapled zip for distribution. Needs a Developer ID certificate and a
  `notarytool` keychain profile; see the script's header.

## Layout

```
Package.swift            HomeLogCore package (GRDB is the only dependency)
Sources/HomeLogCore/
  Schema/                Migrations — the whole schema
  Models/                One GRDB record type per table
  Database/              DatabaseSession + SharedStore (safety layer), CSV export
  Recurrence/            Recurring-task date math (DST-safe)
  Reminders/             Reminders sync rules (pure, unit-tested)
Tests/HomeLogCoreTests/
App/                     SwiftUI app + project.yml (XcodeGen)
  AppModel.swift         All app state and data access
  AppTests/              App-level tests, hosted by the app
Design/AppIcon/          Icon artwork + make-icons.swift generator
Scripts/
```

## Keeping the database in a synced folder

File sync is asynchronous and has no real lock, so HomeLog is designed for
one Mac at a time and protects the data in several ways:

- **Rollback journal, not WAL**, so the database is a single consistent
  file whenever it's at rest.
- **An advisory lock file** (`.homelog.lock`): opening the database while
  another Mac appears to have it open shows a warning.
- **Local snapshots**: a copy of the database is saved to
  `~/Library/Containers/<bundle id>/Data/Library/Application Support/HomeLog/Snapshots/`
  each time it opens (the 5 newest, plus one per day for 30 days).
- **Conflict detection**: "conflicted copy" files left by iCloud Drive or
  Dropbox are reported.

Deleting a record that had attachments moves the freed files to the macOS
Trash rather than deleting them.

## License

[MIT](LICENSE) © 2026 BravoPixels
