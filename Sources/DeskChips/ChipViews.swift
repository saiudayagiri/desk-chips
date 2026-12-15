import AppKit
import SwiftUI

/// Light/dark colour pair, like the tracker's CSS tokens.
private func dyn(_ light: UInt32, _ dark: UInt32, _ alpha: CGFloat = 1) -> Color {
    func c(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                blue: CGFloat(v & 0xff) / 255, alpha: alpha)
    }
    return Color(nsColor: NSColor(name: nil) { ap in
        ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? c(dark) : c(light)
    })
}

/// Surface and hairline colours shared by every card.
enum Tok {
    static let ground = dyn(0xffffff, 0x0f1115)
    static let line = dyn(0xedeff3, 0x242a32)
}

/// How soon something is, as the stamp's countdown. Every stamp is the same blue.
struct Urgency {
    let label: String
    let text: Color, border: Color, fill: Color
    /// Starts within the hour: drawn red and blinking.
    let soon: Bool

    init(_ chip: Chip, now: Date) {
        let secs = chip.start.timeIntervalSince(now)
        let blue = (dyn(0x005ed1, 0x8fc5ff), dyn(0x0673f9, 0x5aa9ff, 0.5), dyn(0x0673f9, 0x5aa9ff, 0.08))
        let red = (dyn(0xc81e1e, 0xfca5a5), dyn(0xdc2626, 0xf87171, 0.7), dyn(0xdc2626, 0xf87171, 0.12))
        // Blue for every chip; only a meeting starting within the hour turns red and blinks.
        soon = secs > 0 && secs <= 3_600
        (text, border, fill) = soon ? red : blue
        if chip.kind == .reminder && secs < 0 {
            label = "LATE"
        } else if secs <= 0 {
            label = "NOW"                            // event in progress
        } else {
            label = Urgency.countdown(secs)
        }
    }

    static func countdown(_ secs: TimeInterval) -> String {
        let mins = Int(secs / 60)
        let d = mins / 1440, h = (mins % 1440) / 60, m = mins % 60
        if d > 0 { return String(format: "%dd %02dh", d, h) }
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        return "\(max(m, 1))m"
    }
}

/// Card outline open on the screen-edge side, like the tracker's `border-r-0 rounded-l-xl`.
struct EdgeCard: Shape {
    var openOnRight: Bool
    var stroke = false
    func path(in r: CGRect) -> Path {
        let rad: CGFloat = 12
        var p = Path()
        let (inner, outer) = openOnRight ? (r.minX, r.maxX) : (r.maxX, r.minX)
        let dir: CGFloat = openOnRight ? 1 : -1
        p.move(to: CGPoint(x: outer, y: r.minY))
        p.addLine(to: CGPoint(x: inner + dir * rad, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: inner, y: r.minY + rad), control: CGPoint(x: inner, y: r.minY))
        p.addLine(to: CGPoint(x: inner, y: r.maxY - rad))
        p.addQuadCurve(to: CGPoint(x: inner + dir * rad, y: r.maxY), control: CGPoint(x: inner, y: r.maxY))
        p.addLine(to: CGPoint(x: outer, y: r.maxY))
        if !stroke { p.closeSubpath() }
        return p
    }
}

/// Which chip the pointer is on. AppKit tracking areas drive it, because SwiftUI's
/// @State needs a macro the Command Line Tools don't ship, and tracking areas also
/// fire while another app is active.
final class HoverModel: ObservableObject {
    @Published private(set) var id: String?
    /// Chip whose Delete button is asking "are you sure?".
    @Published var confirmingDelete: String?
    /// Last action result shown in the details, e.g. an error.
    @Published var message: String?
    /// Called before a chip opens (true) and after the last one has closed (false),
    /// so the panel can grow and shrink around the open card.
    var onExpand: ((Bool) -> Void)?
    private var closing: DispatchWorkItem?

    func enter(_ chipID: String) {
        closing?.cancel()
        guard id != chipID else { return }
        if id == nil { onExpand?(true) }
        confirmingDelete = nil
        message = nil
        withAnimation(.easeOut(duration: 0.2)) { id = chipID }
    }

    /// The tracker keeps the card open 300 ms so the pointer can cross to the details.
    func leave(_ chipID: String) {
        guard id == chipID else { return }
        closing?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.id == chipID else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.id = nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                if self.id == nil { self.onExpand?(false) }
            }
        }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }
}

/// True while `--preview` renders, which can't host AppKit views.
var isPreview = false

extension View {
    /// Reports mouse enter/exit without swallowing clicks.
    @ViewBuilder func trackHover(_ onChange: @escaping (Bool) -> Void) -> some View {
        if isPreview { self } else { background(HoverArea(onChange: onChange)) }
    }
}

/// Mouse enter/exit from an AppKit tracking area; lets clicks pass through.
struct HoverArea: NSViewRepresentable {
    let onChange: (Bool) -> Void
    func makeNSView(context: Context) -> TrackingView {
        let v = TrackingView()
        v.onChange = onChange
        return v
    }
    func updateNSView(_ v: TrackingView, context: Context) { v.onChange = onChange }

    final class TrackingView: NSView {
        var onChange: ((Bool) -> Void)?
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { onChange?(true) }
        override func mouseExited(with event: NSEvent) { onChange?(false) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private let ink = dyn(0x0b0c0e, 0xf2f4f7)
private let inkMid = dyn(0x4a5160, 0xaab2bf)
private let inkFaint = dyn(0x8a92a0, 0x6b7380)

/// One tracker postcard. At rest 108 px of it shows: the 84 px dashed stamp.
/// On hover the whole 312 px card slides out and the details open beside it.
struct ChipView: View {
    let chip: Chip
    let now: Date
    let openOnRight: Bool
    let expanded: Bool
    let onOpen: () -> Void

    var body: some View {
        let u = Urgency(chip, now: now)
        HStack(alignment: .center, spacing: 12) {
            stamp(u)
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chip.title).font(.system(size: 13.5, weight: .bold)).foregroundStyle(ink).lineLimit(1)
                    Text(timeText).font(.system(size: 12)).foregroundStyle(inkMid).lineLimit(1)
                    Text(dayText).font(.system(size: 11)).monospacedDigit().foregroundStyle(inkFaint).lineLimit(1)
                }
                .frame(width: 312 - 12 - 84 - 12 - 28, alignment: .leading)
                .transition(.opacity)
            }
        }
        .padding(12)
        .padding(openOnRight ? .trailing : .leading, expanded ? 16 : 0)   // tracker pr-7: 28 px in all
        .overlay(alignment: openOnRight ? .topTrailing : .topLeading) {
            if expanded {
                Circle().fill(Color(nsColor: chip.calendarColor)).frame(width: 8, height: 8).padding(10)
            }
        }
        .background(
            EdgeCard(openOnRight: openOnRight).fill(Tok.ground)
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                .shadow(color: .black.opacity(expanded ? 0.18 : 0.08), radius: expanded ? 18 : 8, y: expanded ? 10 : 6)
        )
        .overlay(EdgeCard(openOnRight: openOnRight, stroke: true)
            .stroke(expanded ? dyn(0xdfe2e8, 0x343b45) : Tok.line, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    @ViewBuilder private func stamp(_ u: Urgency) -> some View {
        if u.soon && !isPreview {
            // Fades in and out every 0.8 s; only these chips run a timer.
            TimelineView(.periodic(from: .now, by: 0.8)) { ctx in
                let dim = Int(ctx.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 1
                stampBody(u)
                    .opacity(dim ? 0.35 : 1)
                    .animation(.easeInOut(duration: 0.7), value: dim)
            }
        } else {
            stampBody(u)
        }
    }

    private func stampBody(_ u: Urgency) -> some View {
        VStack(spacing: 6) {
            Text(u.label)
                .font(.system(size: 15, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
            Text(chip.title.uppercased())
                .font(.system(size: 10))
                .tracking(0.5)
                .lineLimit(1)
                .truncationMode(.tail)
                .opacity(0.8)
        }
        .foregroundStyle(u.text)
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .frame(width: 84)
        .background(RoundedRectangle(cornerRadius: 8).fill(u.fill))
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(u.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
    }

    var timeText: String { ChipText.time(chip) }
    var dayText: String { ChipText.day(chip, now: now) }
}

enum ChipText {
    static func time(_ c: Chip) -> String {
        if c.kind == .reminder { return c.allDay ? "Reminder, due that day" : "Reminder, due \(hm(c.start))" }
        if c.allDay { return "All day" }
        return "\(hm(c.start)) – \(hm(c.end))"
    }
    static func day(_ c: Chip, now: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.dateFormat = "EEE d MMM"
        let d = cal.isDateInToday(c.start) ? "Today" : cal.isDateInTomorrow(c.start) ? "Tomorrow" : f.string(from: c.start)
        return "\(d) · \(c.calendarName)"
    }
    static func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
    static func status(_ c: Chip, now: Date) -> String {
        let secs = c.start.timeIntervalSince(now)
        if c.kind == .reminder && secs < 0 { return "Overdue" }
        if secs <= 0 { return "Happening now · ends in \(Urgency.countdown(c.end.timeIntervalSince(now)))" }
        return "Starts in \(Urgency.countdown(secs))"
    }
}

/// The story card that opens beside a hovered chip (tracker: 23rem, p-4, rounded-2xl).
/// What the buttons in the details do.
struct ChipActions {
    var open: () -> Void
    var extend: (TimeInterval) -> Void
    var hide: () -> Void
    var hideAllNamed: () -> Void
    var askDelete: () -> Void
    var confirmDelete: () -> Void
    var cancelDelete: () -> Void
}

struct ChipDetail: View {
    let chip: Chip
    let now: Date
    let confirming: Bool
    let message: String?
    let actions: ChipActions
    private var onOpen: () -> Void { actions.open }

    var body: some View {
        let u = Urgency(chip, now: now)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ChipText.status(chip, now: now).uppercased())
                    .font(.system(size: 10, weight: .bold)).tracking(0.5)
                    .foregroundStyle(u.text)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(u.fill))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(u.border, lineWidth: 1))
                Text(chip.title).font(.system(size: 15, weight: .bold)).foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                row("calendar", "\(fullDay) · \(ChipText.time(chip))")
                HStack(spacing: 6) {
                    Circle().fill(Color(nsColor: chip.calendarColor)).frame(width: 7, height: 7).frame(width: 14)
                    Text(chip.calendarName)
                }
                if let loc = chip.location, chip.meetingURL?.absoluteString != loc { row("mappin.and.ellipse", loc) }
                if chip.attendees > 0 { row("person.2", "\(chip.attendees) people") }
            }
            .font(.system(size: 12))
            .foregroundStyle(inkMid)
            if let notes = chip.notes {
                Text(notes.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 11)).foregroundStyle(inkMid)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if let url = chip.meetingURL {
                    pill("Join meeting ↗", primary: true) { NSWorkspace.shared.open(url) }
                }
                pill(chip.kind == .reminder ? "Open in Reminders" : "Open in Calendar", primary: chip.meetingURL == nil, action: onOpen)
            }
            manage
        }
        .padding(16)
        .frame(width: 368, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16).fill(Tok.ground)
                .shadow(color: .black.opacity(0.22), radius: 24, y: 14)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Tok.line, lineWidth: 1))
    }

    /// Extend, hide, delete.
    private var manage: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Tok.line).frame(height: 1)
            if !chip.canModify {
                Text("This calendar is read-only, so it can't be changed from here.")
                    .font(.system(size: 11)).foregroundStyle(inkFaint)
            } else if chip.invited {
                Text("You were invited. Only the organizer can move this meeting.")
                    .font(.system(size: 11)).foregroundStyle(inkFaint)
            } else {
                HStack(spacing: 6) {
                    Text("Extend").font(.system(size: 11, weight: .semibold)).foregroundStyle(inkMid)
                        .frame(width: 52, alignment: .leading)
                    if !chip.allDay { small("+1 h") { actions.extend(3_600) } }
                    small("+1 day") { actions.extend(86_400) }
                    small("+1 week") { actions.extend(7 * 86_400) }
                }
            }
            HStack(spacing: 6) {
                Text("Hide").font(.system(size: 11, weight: .semibold)).foregroundStyle(inkMid)
                    .frame(width: 52, alignment: .leading)
                small("Just this one", action: actions.hide)
                small("All named like this", action: actions.hideAllNamed)
            }
            if chip.canModify {
                HStack(spacing: 6) {
                    Text("Remove").font(.system(size: 11, weight: .semibold)).foregroundStyle(inkMid)
                        .frame(width: 52, alignment: .leading)
                    if confirming {
                        small(chip.invited ? "Yes, remove it" : "Yes, delete", danger: true, action: actions.confirmDelete)
                        small("Cancel", action: actions.cancelDelete)
                    } else {
                        small(chip.invited ? "Remove from my calendar" : "Delete", danger: true, action: actions.askDelete)
                    }
                }
            }
            if let message {
                Text(message).font(.system(size: 11)).foregroundStyle(dyn(0xdc2626, 0xfca5a5))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func small(_ title: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        let tint = danger ? dyn(0xdc2626, 0xfca5a5) : dyn(0x005ed1, 0x8fc5ff)
        let bg = danger ? dyn(0xef4444, 0xef4444, 0.10) : dyn(0x0673f9, 0x5aa9ff, 0.10)
        return Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(bg))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    private var fullDay: String {
        chip.start.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).frame(width: 14)
            Text(text).lineLimit(2)
        }
    }

    private func pill(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(primary ? Color.white : dyn(0x005ed1, 0x8fc5ff))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(primary ? dyn(0x0673f9, 0x2f7fe0) : dyn(0x0673f9, 0x5aa9ff, 0.10)))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }
}

/// Which chips are on the desk: the first one shown, moved by the up and down arrows.
final class Pager: ObservableObject {
    @Published var start = 0
}

/// One day's chips. `all` is every chip that day, also ones on other pages, for the summary.
struct DayGroup: Identifiable {
    let day: Date
    let shown: [Chip]
    let all: [Chip]
    var id: String { "day-\(Int(day.timeIntervalSince1970))" }
}

enum Day {
    /// In-progress events count as today, even if they started earlier.
    static func of(_ c: Chip, now: Date) -> Date { Calendar.current.startOfDay(for: max(c.start, now)) }

    static func isToday(_ d: Date) -> Bool { Calendar.current.isDateInToday(d) }
    static func isTomorrow(_ d: Date) -> Bool { Calendar.current.isDateInTomorrow(d) }

    /// Big line on the date chip: TODAY, TOMORROW, or WED 18.
    static func stamp(_ d: Date) -> String {
        if isToday(d) { return "TODAY" }
        if isTomorrow(d) { return "TOMORROW" }
        return fmt("EEE d", d).uppercased()
    }
    /// "Today · Tue 16 Dec"
    static func long(_ d: Date) -> String {
        let date = fmt("EEE d MMM", d)
        return isToday(d) ? "Today · \(date)" : isTomorrow(d) ? "Tomorrow · \(date)" : fmt("EEEE d MMMM", d)
    }
    static func fmt(_ f: String, _ d: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = f
        return df.string(from: d)
    }
    /// Date chips: the same blue as the meeting chips, solid instead of dashed.
    static func colors(_ d: Date) -> (text: Color, fill: Color) {
        (.white, dyn(0x0673f9, 0x2f7fe0))
    }
    static func count(_ chips: [Chip]) -> String {
        let n = chips.count
        let word = chips.allSatisfy { $0.kind == .event } ? (n == 1 ? "meeting" : "meetings") : (n == 1 ? "item" : "items")
        return "\(n) \(word)"
    }
    /// Time actually booked: overlapping meetings counted once, all-day ones left out.
    static func booked(_ chips: [Chip]) -> TimeInterval {
        let spans = chips.filter { $0.kind == .event && !$0.allDay }.map { ($0.start, $0.end) }.sorted { $0.0 < $1.0 }
        var total: TimeInterval = 0
        var cur: (Date, Date)?
        for s in spans {
            if let c = cur, s.0 <= c.1 { cur = (c.0, max(c.1, s.1)) }
            else { if let c = cur { total += c.1.timeIntervalSince(c.0) }; cur = s }
        }
        if let c = cur { total += c.1.timeIntervalSince(c.0) }
        return total
    }
    static func hours(_ t: TimeInterval) -> String {
        let m = Int(t / 60)
        return m >= 60 ? (m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m") : "\(m)m"
    }
}

/// A date chip: same shape as a meeting chip, solid colour, and it opens a summary of the day.
struct DayChipView: View {
    let group: DayGroup
    let openOnRight: Bool
    let expanded: Bool

    var body: some View {
        let (text, fill) = Day.colors(group.day)
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 5) {
                Text(Day.stamp(group.day))
                    .font(.system(size: Day.isTomorrow(group.day) ? 12.5 : 15, weight: .heavy))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(Day.count(group.all).uppercased())
                    .font(.system(size: 9.5, weight: .semibold)).tracking(0.4).lineLimit(1).opacity(0.9)
            }
            .foregroundStyle(text)
            .padding(.horizontal, 4).padding(.vertical, 9)
            .frame(width: 84)
            .background(RoundedRectangle(cornerRadius: 8).fill(fill))
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Day.long(group.day)).font(.system(size: 13.5, weight: .bold)).foregroundStyle(ink).lineLimit(1)
                    Text("\(Day.count(group.all)) · \(Day.hours(Day.booked(group.all))) booked")
                        .font(.system(size: 12)).foregroundStyle(inkMid).lineLimit(1)
                }
                .frame(width: 312 - 12 - 84 - 12 - 28, alignment: .leading)
                .transition(.opacity)
            }
        }
        .padding(12)
        .padding(openOnRight ? .trailing : .leading, expanded ? 16 : 0)
        .background(
            EdgeCard(openOnRight: openOnRight).fill(Tok.ground)
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                .shadow(color: .black.opacity(expanded ? 0.18 : 0.08), radius: expanded ? 18 : 8, y: expanded ? 10 : 6)
        )
        .overlay(EdgeCard(openOnRight: openOnRight, stroke: true)
            .stroke(expanded ? dyn(0xdfe2e8, 0x343b45) : Tok.line, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/// What opens beside a date chip: the whole day at a glance.
struct DaySummary: View {
    let group: DayGroup
    let now: Date
    let open: (Chip) -> Void

    var body: some View {
        let (text, fill) = Day.colors(group.day)
        let timed = group.all.filter { !$0.allDay }
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Day.long(group.day).uppercased())
                    .font(.system(size: 10, weight: .bold)).tracking(0.5)
                    .foregroundStyle(text)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(fill))
                Text("\(Day.count(group.all)) · \(Day.hours(Day.booked(group.all))) booked")
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(ink)
                if let first = timed.first, let last = timed.max(by: { $0.end < $1.end }) {
                    Text("From \(ChipText.hm(first.start)) to \(ChipText.hm(last.end))\(nextText)")
                        .font(.system(size: 12)).foregroundStyle(inkMid)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(group.all) { c in line(c) }
            }
        }
        .padding(16)
        .frame(width: 368, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16).fill(Tok.ground)
                .shadow(color: .black.opacity(0.22), radius: 24, y: 14)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Tok.line, lineWidth: 1))
    }

    private var nextText: String {
        guard Day.isToday(group.day), let next = group.all.first(where: { $0.start > now }) else { return "" }
        return " · next in \(Urgency.countdown(next.start.timeIntervalSince(now)))"
    }

    private func line(_ c: Chip) -> some View {
        let done = c.end <= now && !c.allDay
        let live = c.start <= now && now < c.end
        return HStack(spacing: 8) {
            Text(c.allDay ? "All day" : ChipText.hm(c.start))
                .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                .frame(width: 46, alignment: .leading)
            Circle().fill(Color(nsColor: c.calendarColor)).frame(width: 7, height: 7)
            Text(c.title).font(.system(size: 12.5)).lineLimit(1)
            Spacer(minLength: 4)
            if live {
                Text("NOW").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(dyn(0x16a34a, 0x16a34a)))
            }
        }
        .foregroundStyle(done ? inkFaint : ink)
        .strikethrough(done, color: inkFaint)
        .padding(.vertical, 4).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(live ? dyn(0x16a34a, 0x4ade80, 0.10) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { open(c) }
    }
}

struct ChipColumn: View {
    @ObservedObject var store: CalendarStore
    @ObservedObject var hover: HoverModel
    @ObservedObject var pager: Pager
    @ObservedObject var settings = Settings.shared

    private var right: Bool { settings.side == .right }

    var body: some View {
        // Spacers above and below keep the chips centred on the screen edge, however few there are.
        VStack(alignment: right ? .trailing : .leading, spacing: 8) {
            Spacer(minLength: 12)
            switch store.access {
            case .unknown:
                note("Loading…")
            case .denied:
                note("Allow calendar access\nto see your chips", action: "Open Settings") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            case .granted:
                if store.chips.isEmpty {
                    note("Nothing in the next\n\(settings.days) days")
                } else {
                    page
                }
            }
            Spacer(minLength: 12)
        }
        .padding(right ? .leading : .trailing, 12)   // room for the shadow
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: right ? .trailing : .leading)
    }

    /// A few cards (date chips count too), and arrows to the pages before and after.
    @ViewBuilder private var page: some View {
        let pages = paginate(store.chips, cards: max(3, settings.perPage))
        let at = min(pager.start, pages.count - 1)
        arrow(up: true, enabled: at > 0) { pager.start = at - 1 }
        ForEach(pages[at]) { g in
            dayRow(g)
            ForEach(g.shown) { chip in row(chip) }
        }
        arrow(up: false, enabled: at < pages.count - 1) { pager.start = at + 1 }
    }

    /// Splits the chips into pages of at most `cards` cards, each day starting with its date chip.
    /// A day that runs onto the next page gets its date chip again at the top.
    private func paginate(_ all: [Chip], cards: Int) -> [[DayGroup]] {
        let now = store.now
        let byDay = Dictionary(grouping: all) { Day.of($0, now: now) }
        var pages: [[DayGroup]] = []
        var page: [(Date, [Chip])] = []
        var used = 0
        func close() {
            pages.append(page.map { DayGroup(day: $0.0, shown: $0.1, all: byDay[$0.0] ?? []) })
            page = []; used = 0
        }
        for c in all {
            let d = Day.of(c, now: now)
            let cost = page.last?.0 == d ? 1 : 2
            if used + cost > cards && !page.isEmpty { close() }
            if page.last?.0 == d { page[page.count - 1].1.append(c); used += 1 }
            else { page.append((d, [c])); used += 2 }
        }
        if !page.isEmpty { close() }
        return pages
    }

    private func dayRow(_ g: DayGroup) -> some View {
        let open = hover.id == g.id
        return DayChipView(group: g, openOnRight: right, expanded: open)
            .trackHover { inside in inside ? hover.enter(g.id) : hover.leave(g.id) }
            .overlay(alignment: right ? .topLeading : .topTrailing) {
                if open {
                    DaySummary(group: g, now: store.now) { store.open($0) }
                        .trackHover { inside in inside ? hover.enter(g.id) : hover.leave(g.id) }
                        .padding(right ? .trailing : .leading, 12)
                        .offset(x: right ? -380 : 380)
                        .transition(.opacity.combined(with: .offset(x: right ? 8 : -8)))
                }
            }
            .zIndex(open ? 1 : 0)
    }

    /// Just an arrow, centred over the chips' stamps. Faded out when there is nothing that way.
    private func arrow(up: Bool, enabled: Bool, go: @escaping () -> Void) -> some View {
        Image(systemName: up ? "chevron.up" : "chevron.down")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(dyn(0x4a5160, 0xaab2bf))
            .frame(width: 30, height: 30)
            .background(Circle().fill(Tok.ground).shadow(color: .black.opacity(0.12), radius: 5, y: 3))
            .overlay(Circle().stroke(Tok.line, lineWidth: 1))
            .opacity(enabled ? 1 : 0.25)
            .frame(width: 108)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { withAnimation(.easeOut(duration: 0.2)) { go() } } }
            .help(up ? "Earlier" : "Later")
    }

    private func row(_ chip: Chip) -> some View {
        let open = hover.id == chip.id
        return ChipView(chip: chip, now: store.now, openOnRight: right, expanded: open) { store.open(chip) }
            .trackHover { inside in inside ? hover.enter(chip.id) : hover.leave(chip.id) }
            // Details hang beside the card, top-aligned, like the tracker's sm:right-full.
            .overlay(alignment: right ? .topLeading : .topTrailing) {
                if open {
                    ChipDetail(chip: chip, now: store.now,
                               confirming: hover.confirmingDelete == chip.id,
                               message: hover.message,
                               actions: actions(for: chip))
                        .trackHover { inside in inside ? hover.enter(chip.id) : hover.leave(chip.id) }
                        .padding(right ? .trailing : .leading, 12)
                        .offset(x: right ? -380 : 380)
                        .transition(.opacity.combined(with: .offset(x: right ? 8 : -8)))
                }
            }
            .zIndex(open ? 1 : 0)
    }

    private func actions(for chip: Chip) -> ChipActions {
        let store = self.store, hover = self.hover
        func attempt(_ work: () throws -> Void) {
            do { try work(); hover.message = nil } catch { hover.message = error.localizedDescription }
        }
        return ChipActions(
            open: { store.open(chip) },
            extend: { secs in attempt { try store.extend(chip, by: secs) } },
            hide: { store.hide(chip) },
            hideAllNamed: { store.hideAllNamed(chip) },
            askDelete: { hover.confirmingDelete = chip.id },
            confirmDelete: {
                hover.confirmingDelete = nil
                attempt { try store.delete(chip) }
            },
            cancelDelete: { hover.confirmingDelete = nil })
    }

    private func note(_ text: String, action: String? = nil, perform: (() -> Void)? = nil) -> some View {
        VStack(spacing: 6) {
            Text(text).font(.system(size: 10, weight: .medium)).multilineTextAlignment(.center)
            if let action, let perform {
                Button(action, action: perform).controlSize(.small)
            }
        }
        .foregroundStyle(.secondary)
        .frame(width: 84)
        .padding(12)
        .background(EdgeCard(openOnRight: right).fill(Tok.ground))
        .overlay(EdgeCard(openOnRight: right, stroke: true).stroke(Tok.line, lineWidth: 1))
    }
}

