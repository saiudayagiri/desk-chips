import AppKit
import SwiftUI

/// What the to-do column's buttons do. The app delegate fills these in.
struct TodoActions {
    var add: () -> Void
    var edit: (UUID) -> Void
    var setStatus: (UUID, Todo.Status) -> Void
    var delete: (UUID) -> Void
}

/// To-do chips use the meeting chips' blue; a late one turns red (it doesn't blink).
struct TodoTone {
    let text: Color, border: Color, fill: Color
    let label: String
    let late: Bool

    init(_ t: Todo, now: Date) {
        late = t.isLate(now: now)
        if late {
            (text, border, fill) = (dyn(0xc81e1e, 0xfca5a5), dyn(0xdc2626, 0xf87171, 0.7), dyn(0xdc2626, 0xf87171, 0.12))
            label = "LATE"
        } else {
            (text, border, fill) = (dyn(0x005ed1, 0x8fc5ff), dyn(0x0673f9, 0x5aa9ff, 0.5), dyn(0x0673f9, 0x5aa9ff, 0.08))
            label = t.isDueToday(now: now) && t.status == .open ? "DUE TODAY" : t.status.label.uppercased()
        }
    }
}

enum TodoText {
    static func due(_ t: Todo, now: Date) -> String? {
        guard let due = t.due else { return nil }
        let cal = Calendar.current
        if cal.isDate(due, inSameDayAs: now) { return "Due today" }
        if cal.isDateInTomorrow(due) { return "Due tomorrow" }
        if cal.isDateInYesterday(due) { return "Was due yesterday" }
        let day = Day.fmt("EEE d MMM", due)
        return t.isLate(now: now) ? "Was due \(day)" : "Due \(day)"
    }

    static func age(_ t: Todo, now: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: t.created),
                                                   to: Calendar.current.startOfDay(for: now)).day ?? 0
        let when = days == 0 ? "today" : days == 1 ? "yesterday" : "\(days) days ago"
        return "Added \(when)"
    }

    static func line(_ t: Todo, now: Date) -> String {
        [t.status.label, due(t, now: now)].compactMap { $0 }.joined(separator: " · ")
    }
}

/// One to-do as a chip: the stamp reads like a sticky note, status on top, title under it.
struct TodoChipView: View {
    let todo: Todo
    let now: Date
    let openOnRight: Bool
    let expanded: Bool
    let onOpen: () -> Void

    var body: some View {
        let tone = TodoTone(todo, now: now)
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 4) {
                Text(tone.label)
                    .font(.system(size: tone.label.count > 6 ? 9 : 10, weight: .heavy)).tracking(0.6)
                    .lineLimit(1)
                Text(todo.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(tone.text)
            .padding(.horizontal, 5)
            .padding(.vertical, 8)
            .frame(width: 84)
            .background(RoundedRectangle(cornerRadius: 8).fill(tone.fill))
            // Dashed while open, solid while you're on it.
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tone.border,
                style: StrokeStyle(lineWidth: todo.status == .doing ? 1.5 : 1, dash: todo.status == .doing ? [] : [3, 2])))
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text(todo.title).font(.system(size: 13.5, weight: .bold)).foregroundStyle(ink).lineLimit(1)
                    Text(TodoText.line(todo, now: now)).font(.system(size: 12)).foregroundStyle(inkMid).lineLimit(1)
                    Text(TodoText.age(todo, now: now)).font(.system(size: 11)).foregroundStyle(inkFaint).lineLimit(1)
                }
                .frame(width: 312 - 12 - 84 - 12 - 28, alignment: .leading)
                .transition(.opacity)
            }
        }
        .modifier(EdgeCardStyle(openOnRight: openOnRight, expanded: expanded))
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}

/// The card around a chip, shared by every chip in the to-do column.
struct EdgeCardStyle: ViewModifier {
    let openOnRight: Bool
    let expanded: Bool
    func body(content: Content) -> some View {
        content
            .padding(12)
            .padding(openOnRight ? .trailing : .leading, expanded ? 16 : 0)
            .background(
                EdgeCard(openOnRight: openOnRight).fill(Tok.ground)
                    .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                    .shadow(color: .black.opacity(expanded ? 0.18 : 0.08), radius: expanded ? 18 : 8, y: expanded ? 10 : 6)
            )
            .overlay(EdgeCard(openOnRight: openOnRight, stroke: true)
                .stroke(expanded ? dyn(0xdfe2e8, 0x343b45) : Tok.line, lineWidth: 1))
    }
}

/// The to-do column's heading chip, solid blue like the date chips.
struct TodoHeadView: View {
    let todos: [Todo]
    let now: Date
    let openOnRight: Bool
    let expanded: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(spacing: 5) {
                Text("TO-DO").font(.system(size: 15, weight: .heavy)).lineLimit(1)
                Text("\(todos.count) OPEN").font(.system(size: 9.5, weight: .semibold)).tracking(0.4).lineLimit(1).opacity(0.9)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4).padding(.vertical, 9)
            .frame(width: 84)
            .background(RoundedRectangle(cornerRadius: 8).fill(dyn(0x0673f9, 0x2f7fe0)))
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your to-dos").font(.system(size: 13.5, weight: .bold)).foregroundStyle(ink).lineLimit(1)
                    Text(TodoHeadView.counts(todos, now: now)).font(.system(size: 12)).foregroundStyle(inkMid).lineLimit(1)
                }
                .frame(width: 312 - 12 - 84 - 12 - 28, alignment: .leading)
                .transition(.opacity)
            }
        }
        .modifier(EdgeCardStyle(openOnRight: openOnRight, expanded: expanded))
        .contentShape(Rectangle())
    }

    static func counts(_ todos: [Todo], now: Date) -> String {
        let doing = todos.filter { $0.status == .doing }.count
        let late = todos.filter { $0.isLate(now: now) }.count
        var parts = ["\(todos.count) open"]
        if doing > 0 { parts.append("\(doing) doing") }
        if late > 0 { parts.append("\(late) late") }
        return parts.joined(separator: " · ")
    }
}

/// The dashed "+ Add" card at the foot of the column.
struct AddTodoCard: View {
    let openOnRight: Bool
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "plus").font(.system(size: 12, weight: .bold))
            Text("ADD").font(.system(size: 11, weight: .heavy)).tracking(0.6)
        }
        .foregroundStyle(dyn(0x005ed1, 0x8fc5ff))
        .frame(width: 84, height: 30)
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(dyn(0x0673f9, 0x5aa9ff, 0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .modifier(EdgeCardStyle(openOnRight: openOnRight, expanded: false))
        .contentShape(Rectangle())
        .onTapGesture(perform: onAdd)
        .help("Add a to-do")
    }
}

/// Small rounded button, the same as in a meeting's details.
func smallButton(_ title: String, danger: Bool = false, selected: Bool = false, action: @escaping () -> Void) -> some View {
    let tint = selected ? Color.white : danger ? dyn(0xdc2626, 0xfca5a5) : dyn(0x005ed1, 0x8fc5ff)
    let bg = selected ? dyn(0x0673f9, 0x2f7fe0) : danger ? dyn(0xef4444, 0xef4444, 0.10) : dyn(0x0673f9, 0x5aa9ff, 0.10)
    return Text(title)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(tint)
        .lineLimit(1)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(bg))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
}

/// The card beside a hovered to-do: the whole note, and buttons to move it along.
struct TodoDetail: View {
    let todo: Todo
    let now: Date
    let confirming: Bool
    let actions: TodoActions
    let askDelete: () -> Void
    let cancelDelete: () -> Void

    var body: some View {
        let tone = TodoTone(todo, now: now)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(TodoText.line(todo, now: now).uppercased())
                    .font(.system(size: 10, weight: .bold)).tracking(0.5)
                    .foregroundStyle(tone.text)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(tone.fill))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(tone.border, lineWidth: 1))
                Text(todo.title).font(.system(size: 15, weight: .bold)).foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let notes = todo.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty {
                Text(notes).font(.system(size: 12)).foregroundStyle(inkMid)
                    .lineLimit(8).fixedSize(horizontal: false, vertical: true)
            }
            Text(TodoText.age(todo, now: now)).font(.system(size: 11)).foregroundStyle(inkFaint)
            VStack(alignment: .leading, spacing: 8) {
                Rectangle().fill(Tok.line).frame(height: 1)
                HStack(spacing: 6) {
                    Text("Status").font(.system(size: 11, weight: .semibold)).foregroundStyle(inkMid)
                        .frame(width: 52, alignment: .leading)
                    smallButton("Open", selected: todo.status == .open) { actions.setStatus(todo.id, .open) }
                    smallButton("Doing", selected: todo.status == .doing) { actions.setStatus(todo.id, .doing) }
                    smallButton("Close it") { actions.setStatus(todo.id, .closed) }
                }
                HStack(spacing: 6) {
                    Text("Note").font(.system(size: 11, weight: .semibold)).foregroundStyle(inkMid)
                        .frame(width: 52, alignment: .leading)
                    smallButton("Edit…") { actions.edit(todo.id) }
                    if confirming {
                        smallButton("Yes, delete", danger: true) { actions.delete(todo.id) }
                        smallButton("Cancel", action: cancelDelete)
                    } else {
                        smallButton("Delete", danger: true, action: askDelete)
                    }
                }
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
}

/// What opens beside the TO-DO chip: every open to-do in one list.
struct TodoSummary: View {
    let todos: [Todo]
    let closedCount: Int
    let now: Date
    let actions: TodoActions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("TO-DO").font(.system(size: 10, weight: .bold)).tracking(0.5)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(dyn(0x0673f9, 0x2f7fe0)))
                Text(TodoHeadView.counts(todos, now: now)).font(.system(size: 15, weight: .bold)).foregroundStyle(ink)
                if closedCount > 0 {
                    Text("\(closedCount) closed, kept in the menu bar under To-dos").font(.system(size: 12)).foregroundStyle(inkMid)
                }
            }
            if todos.isEmpty {
                Text("Nothing open. Add what you want to get done, and it stays here until you close it.")
                    .font(.system(size: 12)).foregroundStyle(inkMid).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(todos) { t in line(t) }
                }
            }
            smallButton("+ New to-do", action: actions.add)
        }
        .padding(16)
        .frame(width: 368, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16).fill(Tok.ground)
                .shadow(color: .black.opacity(0.22), radius: 24, y: 14)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Tok.line, lineWidth: 1))
    }

    private func line(_ t: Todo) -> some View {
        let tone = TodoTone(t, now: now)
        return HStack(spacing: 8) {
            Text(tone.label == "DUE TODAY" ? "TODAY" : tone.label)
                .font(.system(size: 9, weight: .heavy)).tracking(0.4)
                .foregroundStyle(tone.text)
                .frame(width: 46, alignment: .leading)
            Text(t.title).font(.system(size: 12.5)).foregroundStyle(ink).lineLimit(1)
            Spacer(minLength: 4)
        }
        .padding(.vertical, 4).padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture { actions.edit(t.id) }
    }
}

/// Round arrow that pages a column. Faded out when there is nothing that way.
struct PageArrow: View {
    let up: Bool
    let enabled: Bool
    let go: () -> Void

    var body: some View {
        Image(systemName: up ? "chevron.up" : "chevron.down")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(inkMid)
            .frame(width: 30, height: 30)
            .background(Circle().fill(Tok.ground).shadow(color: .black.opacity(0.12), radius: 5, y: 3))
            .overlay(Circle().stroke(Tok.line, lineWidth: 1))
            .opacity(enabled ? 1 : 0.25)
            .frame(width: 108)
            .contentShape(Rectangle())
            .onTapGesture { if enabled { withAnimation(.easeOut(duration: 0.2)) { go() } } }
            .help(up ? "Earlier" : "Later")
    }
}

/// The to-do column, on the screen edge opposite the meetings.
struct TodoColumn: View {
    @ObservedObject var store: TodoStore
    @ObservedObject var hover: HoverModel
    @ObservedObject var pager: Pager
    @ObservedObject var settings = Settings.shared
    let actions: TodoActions
    /// Cards per page; the user's setting unless a preview asks for more.
    var cards: Int? = nil

    static let headID = "todo-head"
    /// Meetings on the right put the to-dos on the left, and the other way round.
    private var right: Bool { settings.side == .left }

    var body: some View {
        let open = store.active
        let pages = Self.paginate(open, cards: max(3, cards ?? settings.perPage))
        let at = min(pager.start, pages.count - 1)
        VStack(alignment: right ? .trailing : .leading, spacing: 8) {
            Spacer(minLength: 12)
            if pages.count > 1 { PageArrow(up: true, enabled: at > 0) { pager.start = at - 1 } }
            head(open)
            ForEach(pages[at]) { t in row(t) }
            if pages.count > 1 { PageArrow(up: false, enabled: at < pages.count - 1) { pager.start = at + 1 } }
            AddTodoCard(openOnRight: right, onAdd: actions.add)
            Spacer(minLength: 12)
        }
        .padding(right ? .leading : .trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: right ? .trailing : .leading)
    }

    /// The heading chip counts as a card, so each page holds `cards - 1` to-dos.
    static func paginate(_ todos: [Todo], cards: Int) -> [[Todo]] {
        let per = max(1, cards - 1)
        guard !todos.isEmpty else { return [[]] }
        return stride(from: 0, to: todos.count, by: per).map { Array(todos[$0..<min($0 + per, todos.count)]) }
    }

    private func head(_ open: [Todo]) -> some View {
        let id = Self.headID
        let isOpen = hover.id == id
        return TodoHeadView(todos: open, now: store.now, openOnRight: right, expanded: isOpen)
            .trackHover { inside in inside ? hover.enter(id) : hover.leave(id) }
            .overlay(alignment: right ? .topLeading : .topTrailing) {
                if isOpen {
                    TodoSummary(todos: open, closedCount: store.closedList.count, now: store.now, actions: actions)
                        .trackHover { inside in inside ? hover.enter(id) : hover.leave(id) }
                        .padding(right ? .trailing : .leading, 12)
                        .offset(x: right ? -380 : 380)
                        .transition(.opacity.combined(with: .offset(x: right ? 8 : -8)))
                }
            }
            .zIndex(isOpen ? 1 : 0)
    }

    private func row(_ t: Todo) -> some View {
        let id = t.id.uuidString
        let isOpen = hover.id == id
        return TodoChipView(todo: t, now: store.now, openOnRight: right, expanded: isOpen) { actions.edit(t.id) }
            .trackHover { inside in inside ? hover.enter(id) : hover.leave(id) }
            .overlay(alignment: right ? .topLeading : .topTrailing) {
                if isOpen {
                    TodoDetail(todo: t, now: store.now, confirming: hover.confirmingDelete == id,
                               actions: actions,
                               askDelete: { hover.confirmingDelete = id },
                               cancelDelete: { hover.confirmingDelete = nil })
                        .trackHover { inside in inside ? hover.enter(id) : hover.leave(id) }
                        .padding(right ? .trailing : .leading, 12)
                        .offset(x: right ? -380 : 380)
                        .transition(.opacity.combined(with: .offset(x: right ? 8 : -8)))
                }
            }
            .zIndex(isOpen ? 1 : 0)
    }
}
