import AppKit
import Foundation

/// One to-do: a note you keep on the desk until you close it.
struct Todo: Codable, Identifiable, Equatable {
    enum Status: String, Codable, CaseIterable {
        case open, doing, closed
        var label: String {
            switch self {
            case .open: return "Open"
            case .doing: return "Doing"
            case .closed: return "Closed"
            }
        }
    }

    var id = UUID()
    var title: String
    var notes = ""
    var status = Status.open
    var created = Date()
    var updated = Date()
    /// A day, not a time: the to-do is late once that day is over.
    var due: Date?
    var closed: Date?

    func isLate(now: Date) -> Bool {
        guard let due, status != .closed else { return false }
        return Calendar.current.startOfDay(for: due) < Calendar.current.startOfDay(for: now)
    }
    func isDueToday(now: Date) -> Bool {
        guard let due, status != .closed else { return false }
        return Calendar.current.isDate(due, inSameDayAs: now)
    }
}

/// Keeps the to-dos in a JSON file on this Mac. Nothing leaves the laptop.
final class TodoStore: ObservableObject {
    @Published private(set) var todos: [Todo] = []
    @Published private(set) var now = Date()
    /// Last save or load problem, shown in the menu.
    @Published private(set) var problem: String?

    let file: URL
    private var tick: Timer?
    private let sample: Bool

    init(file: URL? = nil, sample: [Todo]? = nil) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DeskChips", isDirectory: true)
        self.file = file ?? dir.appendingPathComponent("todos.json")
        self.sample = sample != nil
        if let sample { todos = sample; return }
        load()
        tick = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.now = Date() }
    }

    /// Still on the desk: doing first, then late, then by due day, then oldest first so nothing sinks.
    var active: [Todo] {
        let n = now
        return todos.filter { $0.status != .closed }.sorted { a, b in
            if (a.status == .doing) != (b.status == .doing) { return a.status == .doing }
            if a.isLate(now: n) != b.isLate(now: n) { return a.isLate(now: n) }
            switch (a.due, b.due) {
            case let (x?, y?) where !Calendar.current.isDate(x, inSameDayAs: y): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.created < b.created
            }
        }
    }

    /// Closed ones, newest first. Kept so you can look back or reopen.
    var closedList: [Todo] {
        todos.filter { $0.status == .closed }.sorted { ($0.closed ?? $0.updated) > ($1.closed ?? $1.updated) }
    }

    func todo(_ id: UUID) -> Todo? { todos.first { $0.id == id } }

    func add(_ t: Todo) {
        var t = t
        t.created = Date(); t.updated = Date()
        if t.status == .closed { t.closed = Date() }
        todos.append(t)
        save()
    }

    func update(_ t: Todo) {
        guard let i = todos.firstIndex(where: { $0.id == t.id }) else { return }
        var t = t
        t.updated = Date()
        if t.status == .closed && todos[i].status != .closed { t.closed = Date() }
        if t.status != .closed { t.closed = nil }
        todos[i] = t
        save()
    }

    func setStatus(_ id: UUID, _ status: Todo.Status) {
        guard var t = todo(id) else { return }
        t.status = status
        update(t)
    }

    func delete(_ id: UUID) {
        todos.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }   // no file yet: nothing to load
        do {
            todos = try Self.decoder.decode([Todo].self, from: data)
        } catch {
            // Keep the unreadable file instead of writing over it.
            let keep = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: keep)
            problem = "Couldn't read the to-do file, so it was kept as \(keep.lastPathComponent)."
        }
    }

    private func save() {
        guard !sample else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(todos).write(to: file, options: .atomic)
            problem = nil
        } catch {
            problem = "Couldn't save to-dos: \(error.localizedDescription)"
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
