# Contributing to DeskChips

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Reporting a bug

Open an issue with:

- your macOS version
- what you expected, and what happened instead
- which kind of calendar was involved (iCloud, Google, Exchange, subscribed), if it matters

Please leave out real meeting titles or people's names; describe them instead.

## Making a change

1. Fork the repo and create a branch off `main`.
2. Build with `./build.sh --install` and try your change on your own desktop.
3. If you change how chips look, attach before and after pictures. `DeskChips --preview out.png`
   renders the column with made-up meetings, so you don't need to share your own calendar.
4. Open a pull request that explains what changed and why.

## Windows and Linux

DeskChips is Mac-only for now. If you'd like to build a Windows or Linux version, open an issue
first describing how it would read calendars on that system, so the work isn't wasted.

## Code notes

- Plain Swift Package, no dependencies. `Sources/DeskChips/`:
  - `CalendarStore.swift`: reads calendars and reminders through EventKit and turns them into chips
  - `ChipViews.swift`: the column, the chips, the hover cards and the arrows
  - `AppDelegate.swift`: the desktop panel and the menu bar menu
  - `Settings.swift`: preferences, kept in UserDefaults
- The code builds with the Command Line Tools alone, which don't ship SwiftUI's macro plugins. So
  views use `ObservableObject` and `@Published`, not `@State` or `@Observable`.
- Nothing may send calendar data off the Mac. DeskChips has no server, account or tracking, and it should stay that way.

By contributing you agree that your work is released under the [MIT License](LICENSE).
