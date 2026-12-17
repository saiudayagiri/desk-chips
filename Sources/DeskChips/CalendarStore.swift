import AppKit
import EventKit

struct Chip: Identifiable, Equatable {
    enum Kind { case event, reminder }
    let id: String
    let kind: Kind
    let title: String
    let calendarName: String
    let calendarColor: NSColor
    let start: Date
    let end: Date
    let allDay: Bool
    let itemIdentifier: String
    var location: String? = nil
    var notes: String? = nil
    var meetingURL: URL? = nil
    var attendees: Int = 0
    var calendarID: String = ""
    /// The calendar lets us change or delete this item.
    var canModify: Bool = true
    /// Someone else's meeting you were invited to: only the organizer can move it.
    var invited: Bool = false

    /// First Meet / Zoom / Teams / Webex link in the event, else the event's own URL.
    static func meetingLink(in texts: [String?], fallback: URL?) -> URL? {
        let re = try! NSRegularExpression(
            pattern: "https?://[^\\s<>\"]*(meet\\.google\\.com|zoom\\.us|teams\\.microsoft\\.com|teams\\.live\\.com|webex\\.com)[^\\s<>\"]*",
            options: .caseInsensitive)
        for t in texts.compactMap({ $0 }) {
            if let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
               let r = Range(m.range, in: t), let u = URL(string: String(t[r])) { return u }
        }
        return fallback
    }
}

/// Reads events and reminders from every calendar macOS syncs
/// (iCloud, Google, Exchange, subscribed .ics) through EventKit.
final class CalendarStore: ObservableObject {
    enum Access { case unknown, granted, denied }

    let store = EKEventStore()
    private let settings = Settings.shared

    @Published private(set) var chips: [Chip] = []
    @Published private(set) var access: Access = .unknown
    @Published private(set) var now = Date()

    private var tick: Timer?

    /// For `DeskChips --preview`: show these chips instead of reading the calendars.
    func showSample(_ sample: [Chip], now: Date) {
        chips = sample
        self.now = now
        access = .granted
    }
    private var lastReload = Date.distantPast

    init() {
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in self?.reload() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.reload() }

        // Countdowns update every 30 s; a full re-read every 5 min as a safety net.
        tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            if self.now.timeIntervalSince(self.lastReload) > 300 { self.reload() }
            else { self.dropFinished() }
        }
    }

    var eventCalendars: [EKCalendar] { store.calendars(for: .event) }
    var reminderCalendars: [EKCalendar] {
        EKEventStore.authorizationStatus(for: .reminder) == .fullAccess ? store.calendars(for: .reminder) : []
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            guard let self else { return }
            self.store.requestFullAccessToReminders { _, _ in
                DispatchQueue.main.async {
                    self.access = granted ? .granted : .denied
                    self.reload()
                }
            }
        }
    }

    func reload() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            access = .denied
            return
        }
        access = .granted
        autoHideNoise()
        now = Date()
        lastReload = now
        let now = self.now
        let horizon = Calendar.current.date(byAdding: .day, value: settings.days, to: now)!

        var events: [Chip] = []
        let cals = eventCalendars.filter { !settings.hidden.contains($0.calendarIdentifier) }
        if !cals.isEmpty {
            let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-86_400), end: horizon, calendars: cals)
            for e in store.events(matching: pred) where e.endDate > now && e.status != .canceled {
                events.append(Chip(
                    id: "\(e.eventIdentifier ?? e.calendarItemIdentifier)-\(e.startDate.timeIntervalSince1970)",
                    kind: .event,
                    title: e.title ?? "(no title)",
                    calendarName: e.calendar.title,
                    calendarColor: e.calendar.color ?? .systemBlue,
                    start: e.startDate, end: e.endDate, allDay: e.isAllDay,
                    itemIdentifier: e.eventIdentifier ?? e.calendarItemIdentifier,
                    location: e.location.flatMap { $0.isEmpty ? nil : $0 },
                    notes: e.notes.flatMap { $0.isEmpty ? nil : $0 },
                    meetingURL: Chip.meetingLink(in: [e.location, e.notes, e.url?.absoluteString], fallback: e.url),
                    attendees: e.attendees?.count ?? 0,
                    calendarID: e.calendar.calendarIdentifier,
                    canModify: e.calendar.allowsContentModifications,
                    invited: e.hasAttendees && !(e.organizer?.isCurrentUser ?? true)))
            }
        }

        let rcals = reminderCalendars.filter { !settings.hidden.contains($0.calendarIdentifier) }
        guard !rcals.isEmpty else {
            publish(events)
            return
        }
        // Incomplete reminders due up to the horizon; overdue ones from the last 14 days show as LATE.
        let pred = store.predicateForIncompleteReminders(
            withDueDateStarting: now.addingTimeInterval(-14 * 86_400), ending: horizon, calendars: rcals)
        store.fetchReminders(matching: pred) { [weak self] reminders in
            let rChips: [Chip] = (reminders ?? []).compactMap { r in
                guard var comps = r.dueDateComponents else { return nil }
                let dateOnly = comps.hour == nil
                if dateOnly { comps.hour = 23; comps.minute = 59 }   // due "that day" = end of the day
                guard let due = Calendar.current.date(from: comps) else { return nil }
                return Chip(
                    id: r.calendarItemIdentifier, kind: .reminder,
                    title: r.title ?? "(no title)",
                    calendarName: r.calendar.title,
                    calendarColor: r.calendar.color ?? .systemOrange,
                    start: due, end: due, allDay: dateOnly,
                    itemIdentifier: r.calendarItemIdentifier,
                    notes: r.notes.flatMap { $0.isEmpty ? nil : $0 },
                    calendarID: r.calendar.calendarIdentifier,
                    canModify: r.calendar.allowsContentModifications)
            }
            DispatchQueue.main.async { self?.publish(events + rChips) }
        }
    }

    /// Holiday / festival / birthday calendars are hidden the first time they appear.
    /// Switching one back on in the menu sticks, because it's then in `seen`.
    private func autoHideNoise() {
        let noise = try! NSRegularExpression(
            pattern: "holiday|festival|observance|birthday|siri suggestion|found in", options: .caseInsensitive)
        var lines: [String] = []
        for cal in eventCalendars + reminderCalendars {
            let id = cal.calendarIdentifier
            if !settings.seen.contains(id) {
                settings.seen.insert(id)
                let t = cal.title
                if cal.type == .birthday || noise.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil {
                    settings.hidden.insert(id)
                }
            }
            let state = settings.hidden.contains(id) ? "hidden" : "shown"
            lines.append("\(state)\t\(cal.source.title)\t\(cal.title)")
        }
        // Calendar names only (no events) so the setup can be checked without opening the app.
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/DeskChips")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? lines.sorted().joined(separator: "\n")
            .write(to: dir.appendingPathComponent("calendars.txt"), atomically: true, encoding: .utf8)
    }

    private func publish(_ all: [Chip]) {
        let names = Set(settings.hiddenTitles.map { $0.lowercased() })
        chips = all.filter {
            settings.hiddenItems[$0.id] == nil && !names.contains($0.title.lowercased())
        }.sorted { $0.start < $1.start }
    }

    private func dropFinished() {
        let kept = chips.filter { $0.kind == .reminder || $0.end > now }
        if kept.count != chips.count { chips = kept }
    }

    // MARK: Actions

    enum ActionError: LocalizedError {
        case notFound
        var errorDescription: String? { "Couldn't find this item in your calendar any more. Try Refresh." }
    }

    /// The exact occurrence behind a chip (recurring events share one identifier).
    private func event(for chip: Chip) -> EKEvent? {
        guard let cal = store.calendar(withIdentifier: chip.calendarID) else { return nil }
        let pred = store.predicateForEvents(withStart: chip.start.addingTimeInterval(-1),
                                            end: chip.end.addingTimeInterval(1), calendars: [cal])
        return store.events(matching: pred).first {
            ($0.eventIdentifier ?? $0.calendarItemIdentifier) == chip.itemIdentifier && $0.startDate == chip.start
        }
    }

    private func reminder(for chip: Chip) -> EKReminder? {
        store.calendarItem(withIdentifier: chip.itemIdentifier) as? EKReminder
    }

    /// Deletes this occurrence only (never the whole series).
    func delete(_ chip: Chip) throws {
        switch chip.kind {
        case .event:
            guard let e = event(for: chip) else { throw ActionError.notFound }
            try store.remove(e, span: .thisEvent, commit: true)
        case .reminder:
            guard let r = reminder(for: chip) else { throw ActionError.notFound }
            try store.remove(r, commit: true)
        }
        reload()
    }

    /// Moves the deadline later, keeping an event's length. This occurrence only.
    func extend(_ chip: Chip, by secs: TimeInterval) throws {
        switch chip.kind {
        case .event:
            guard let e = event(for: chip) else { throw ActionError.notFound }
            e.startDate = e.startDate.addingTimeInterval(secs)
            e.endDate = e.endDate.addingTimeInterval(secs)
            try store.save(e, span: .thisEvent, commit: true)
        case .reminder:
            guard let r = reminder(for: chip) else { throw ActionError.notFound }
            var comps = Calendar.current.dateComponents(
                chip.allDay ? [.year, .month, .day] : [.year, .month, .day, .hour, .minute],
                from: chip.start.addingTimeInterval(secs))
            comps.calendar = Calendar.current
            r.dueDateComponents = comps
            try store.save(r, commit: true)
        }
        reload()
    }

    /// Hides one chip from the desk. Nothing changes in the calendar.
    func hide(_ chip: Chip) {
        settings.hiddenItems[chip.id] = chip.title
        chips.removeAll { $0.id == chip.id }
    }

    /// Hides every chip with this name, now and in future (e.g. a recurring meeting).
    func hideAllNamed(_ chip: Chip) {
        if !settings.hiddenTitles.contains(where: { $0.caseInsensitiveCompare(chip.title) == .orderedSame }) {
            settings.hiddenTitles.append(chip.title)
        }
        chips.removeAll { $0.title.caseInsensitiveCompare(chip.title) == .orderedSame }
    }

    func unhideItem(_ id: String) {
        settings.hiddenItems[id] = nil
        reload()
    }

    func unhideTitle(_ title: String) {
        settings.hiddenTitles.removeAll { $0 == title }
        reload()
    }

    /// Opens the item in Calendar / Reminders.
    func open(_ chip: Chip) {
        let ws = NSWorkspace.shared
        switch chip.kind {
        case .event:
            if let url = URL(string: "ical://ekevent/\(chip.itemIdentifier)?method=show&options=more"),
               ws.open(url) { return }
            ws.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        case .reminder:
            ws.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
        }
    }
}
