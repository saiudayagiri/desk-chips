import Foundation

/// User preferences, stored in UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    enum Side: String { case right, left }

    /// Calendar identifiers the user has switched off.
    @Published var hidden: Set<String> {
        didSet { d.set(Array(hidden), forKey: "hidden") }
    }
    /// Every calendar seen so far, so noise calendars are auto-hidden only the first time.
    @Published var seen: Set<String> {
        didSet { d.set(Array(seen), forKey: "seen") }
    }
    /// Single chips hidden from the desk: chip id → title. Calendar is untouched.
    @Published var hiddenItems: [String: String] {
        didSet { d.set(hiddenItems, forKey: "hiddenItems") }
    }
    /// Names hidden for good, e.g. a recurring meeting you're not part of (matched ignoring case).
    @Published var hiddenTitles: [String] {
        didSet { d.set(hiddenTitles, forKey: "hiddenTitles") }
    }
    /// How many days ahead to show.
    @Published var days: Int {
        didSet { d.set(days, forKey: "days") }
    }
    /// false = sits on the wallpaper under windows; true = floats above everything.
    @Published var onTop: Bool {
        didSet { d.set(onTop, forKey: "onTop") }
    }
    @Published var side: Side {
        didSet { d.set(side.rawValue, forKey: "side") }
    }
    /// Minutes before a meeting to play the chime; 0 = off.
    @Published var alertMinutes: Int {
        didSet { d.set(alertMinutes, forKey: "alertMinutes") }
    }
    /// macOS sound name for the chime.
    @Published var alertSound: String {
        didSet { d.set(alertSound, forKey: "alertSound") }
    }
    /// How many cards (date chips included) show at once; the arrows page through the rest.
    @Published var perPage: Int {
        didSet { d.set(perPage, forKey: "perPage") }
    }

    /// The to-do column on the opposite edge. On unless switched off.
    @Published var showTodos: Bool {
        didSet { d.set(showTodos, forKey: "showTodos") }
    }

    private init() {
        hidden = Set(d.stringArray(forKey: "hidden") ?? [])
        seen = Set(d.stringArray(forKey: "seen") ?? [])
        hiddenItems = d.dictionary(forKey: "hiddenItems") as? [String: String] ?? [:]
        hiddenTitles = d.stringArray(forKey: "hiddenTitles") ?? []
        let storedDays = d.integer(forKey: "days")
        days = storedDays > 0 ? storedDays : 60
        onTop = d.bool(forKey: "onTop")
        side = Side(rawValue: d.string(forKey: "side") ?? "") ?? .right
        alertMinutes = d.object(forKey: "alertMinutes") as? Int ?? 5
        alertSound = d.string(forKey: "alertSound").flatMap { Alerter.sounds.contains($0) ? $0 : nil } ?? Alerter.defaultSound
        let storedPer = d.integer(forKey: "perPage")
        perPage = storedPer > 0 ? storedPer : 6
        showTodos = d.object(forKey: "showTodos") as? Bool ?? true
    }
}
