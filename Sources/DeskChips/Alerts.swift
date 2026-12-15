import AppKit

/// Plays a chime shortly before each timed meeting, so it's heard even while you work in another app.
final class Alerter {
    /// DeskChips' own chimes (Resources/Sounds, made by tools/make_chimes.py), in menu order.
    static let sounds = ["Rise", "Ding-dong", "Bell", "Sparkle", "Pluck", "Soft"]
    static let defaultSound = "Rise"
    static let leads = [1, 5, 10, 15]

    private let store: CalendarStore
    private let settings = Settings.shared
    private var fired = Set<String>()
    private var timer: Timer?
    /// Called when a chime plays, with the meeting's start time.
    var onAlert: ((Chip) -> Void)?

    init(store: CalendarStore) {
        self.store = store
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        let lead = settings.alertMinutes
        guard lead > 0 else { return }
        let now = Date()
        for chip in store.chips where chip.kind == .event && !chip.allDay {
            let key = "\(chip.id)@\(chip.start.timeIntervalSince1970)"
            guard !fired.contains(key) else { continue }
            let alertAt = chip.start.addingTimeInterval(-Double(lead) * 60)
            if now >= alertAt && now < chip.start {
                fired.insert(key)
                Alerter.play(settings.alertSound, times: 3)
                onAlert?(chip)
            }
        }
    }

    private static func sound(_ name: String) -> NSSound? {
        let file = (sounds.contains(name) ? name : defaultSound).lowercased()
        guard let url = Bundle.main.url(forResource: file, withExtension: "wav", subdirectory: "Sounds") else { return nil }
        return NSSound(contentsOf: url, byReference: false)
    }

    /// Plays a chime a few times in a row, each starting as the last one ends.
    static func play(_ name: String, times: Int = 1) {
        guard let sound = sound(name) else { return }
        let gap = max(sound.duration, 0.8) + 0.15
        for i in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + gap * Double(i)) {
                (sound.copy() as? NSSound)?.play()
            }
        }
    }
}
