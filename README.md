<img src="docs/icon.png" width="96" height="96" alt="DeskChips icon: a solid blue chip above a dashed one">

# DeskChips

Still missing meetings? DeskChips keeps every upcoming meeting counting down at the edge of your Mac
screen, and plays a chime before it starts, even while you're busy in another app.

**[Website and setup guide](https://saiudayagiri.github.io/desk-chips/)** · **[Download for Mac](https://github.com/saiudayagiri/desk-chips/releases/latest/download/DeskChips.zip)**

<p>
  <img src="docs/day-summary.png" width="420" alt="Date chips for Today and Tomorrow with meeting chips under them; hovering Today shows a summary of the day">
  <img src="docs/chip-actions.png" width="420" alt="Hovering a meeting chip shows its details and actions: extend, hide, delete">
</p>

DeskChips reads the calendars your Mac already syncs (iCloud, Google, Exchange, subscribed `.ics`)
and Reminders that have a due date. Your to-dos are kept in a file on your Mac. **Nothing leaves your Mac**: there is no account, server or tracking.

## What it does

- **A chip for every meeting and reminder**, counting down: `22h 08m`, `1d 09h`, then `NOW` while it
  runs. An overdue reminder shows `LATE`. A meeting that starts within the hour turns red and
  blinks.
- **A chime before every meeting**, 5 minutes before by default (or 1, 10, 15, or off), from six
  chimes made for DeskChips ([listen to them](https://saiudayagiri.github.io/desk-chips/#chimes)). The chips also
  come in front of your windows until the meeting starts, so you see it from any app.
- **Date chips** (Today, Tomorrow, Fri 18 …) head each day. Hover one for the day at a glance: how many
  meetings, how much time is booked, first to last, and what's next.
- **A short, centred column.** It shows a few chips at a time (4, 6, 8 or 10) with up and down arrows
  to page through the rest.
- **Hover a chip for its details and actions:**
  - **Extend** by 1 hour, 1 day or 1 week. This moves only this occurrence and keeps its length.
  - **Hide** just this one, or everything with this name (handy for a recurring meeting you're not in).
    The calendar itself is untouched.
  - **Delete** this occurrence. It asks first and never deletes a whole series.
  - Click a chip to open it in Calendar or Reminders.
- **To-dos on the other edge.** Add the work you want to get done and it stays on your desk as a chip
  until you close it. Each one is a note you can edit, with a status (Open, Doing, Closed) and an
  optional due day. A to-do past its due day turns red. Closed ones are kept, and you can reopen them
  from the menu. Switch the column off in the menu bar under **To-dos**.
- **Menu bar icon** for: the chime, days ahead (7 to 90), which calendars, chips at once, always on top,
  left or right edge, launch at login, and bringing back hidden chips.

## Install

1. Download `DeskChips-x.y.z.zip` from [Releases](../../releases), unzip it, and move **DeskChips** to
   your Applications folder.
2. Open it. DeskChips isn't notarised by Apple yet, so the first time macOS blocks it. Go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
3. Allow access to Calendars and Reminders when asked.

Needs macOS 14 (Sonoma) or later, on Apple silicon or Intel.

**Windows and Linux:** not yet. DeskChips is a native Mac app today. A port is very welcome as a
contribution; open an issue first so we can agree on how it reads calendars there.

To add a Google or Outlook calendar, add the account in **System Settings → Internet Accounts**.
DeskChips picks it up automatically.

## Build from source

    git clone https://github.com/saiudayagiri/desk-chips.git
    cd desk-chips
    ./build.sh            # builds build/DeskChips.app
    ./build.sh --install  # also moves it to ~/Applications and opens it
    ./build.sh --zip      # also packs build/DeskChips-<version>.zip

Swift 5.9 or later. Xcode isn't needed: the Command Line Tools are enough
(`xcode-select --install`). Each build is signed ad hoc, so macOS may ask for calendar access again
after you rebuild.

To check the layout without calendar access, render it with made-up meetings:

    build/DeskChips.app/Contents/MacOS/DeskChips --preview out.png        # the column
    build/DeskChips.app/Contents/MacOS/DeskChips --preview out.png 0 p0   # hovering the first meeting

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)

## Dedication

DeskChips was dreamed up on 13 December 2026, the day my friend Srihari Varma and Rishitha got married. It’s a gift to them.
