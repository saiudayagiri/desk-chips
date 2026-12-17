import AppKit
import SwiftUI

/// `DeskChips --preview out.png [first] [hover-id]` draws the chip column with made-up events,
/// to check the layout without calendar access or a screenshot.
@MainActor
enum Preview {
    static func render(to path: String, first: Int, hoverID: String?) {
        isPreview = true
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func at(_ day: Int, _ hour: Int, _ min: Int = 0) -> Date {
            cal.date(byAdding: .minute, value: day * 1440 + hour * 60 + min, to: today)!
        }
        // A pretend clock at 12:22 today, so the meetings sit in office hours.
        let now = at(0, 12, 22)
        let rows: [(String, Int, Int, Int, Int, NSColor)] = [
            ("Tiru catch-up", 0, 13, 0, 30, .systemRed),
            ("Srihari & Rishitha lunch", 0, 13, 30, 60, .systemGreen),
            ("Teja review", 0, 15, 0, 60, .systemBlue),
            ("Kishore & Swathi sync", 0, 17, 30, 30, .systemBlue),
            ("Mahendra sync", 1, 10, 0, 15, .systemBlue),
            ("Prassu design meeting", 1, 11, 30, 60, .systemBlue),
            ("Prasad & Ratnasri review", 1, 14, 0, 60, .systemBlue),
            ("Aman update", 1, 16, 30, 30, .systemBlue),
            ("Kishore's farewell", 3, 17, 0, 90, .systemPurple),
            ("Prahlad trip", 5, 10, 0, 120, .systemOrange),
        ]
        let chips = rows.enumerated().map { i, r in
            Chip(id: i == 0 ? "soon" : "p\(i)", kind: .event, title: r.0, calendarName: i == 1 || i == 8 ? "Personal" : "Work",
                 calendarColor: r.5, start: at(r.1, r.2, r.3), end: at(r.1, r.2, r.3 + r.4), allDay: false,
                 itemIdentifier: "p\(i)",
                 notes: i == 0 ? "Go over the launch checklist with Yatharth." : nil,
                 meetingURL: i == 0 ? URL(string: "https://meet.example.com/abc-defg-hij") : nil)
        }
        let store = CalendarStore()
        store.showSample(chips, now: now)
        let pager = Pager()
        pager.start = first
        let hover = HoverModel()
        if let hoverID { hover.enter(hoverID) }
        let width: CGFloat = hoverID == nil ? 140 : 720
        let view = ChipColumn(store: store, hover: hover, pager: pager)
            .frame(width: width, height: 760)
            .padding(.leading, 24)   // room for the cards' shadows; background stays transparent
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("render failed"); exit(1)
        }
        try! png.write(to: URL(fileURLWithPath: path))
        print("wrote \(path)")
    }

    /// `DeskChips --preview-todos out.png [head|t0|t1…]` draws the to-do column with made-up to-dos.
    static func renderTodos(to path: String, hover: String?) {
        isPreview = true
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }
        var sample: [Todo] = [
            Todo(title: "Q1 plan with Anuj", notes: "Goals, owners and the three big bets.\nShare a draft with Himanshu by Friday.",
                 status: .doing, created: day(-3)),
            Todo(title: "Srihari & Rishitha's wedding",
                 notes: "Travel with Himanshu on Friday evening. The gift is packed.", created: day(-20)),
            Todo(title: "Send Ritesh the photos", created: day(-9), due: day(-1)),
            Todo(title: "Book tickets with Shivam", created: day(-2), due: day(0)),
            Todo(title: "Reply to Gaurav", created: day(-1)),
            Todo(title: "Review Adarsh's pull request", created: day(0)),
            Todo(title: "Clean up old files", status: .closed, created: day(-6), closed: day(-1)),
        ]
        for i in sample.indices { sample[i].updated = sample[i].created }
        let store = TodoStore(sample: sample)
        let hoverModel = HoverModel()
        if let hover {
            if hover == "head" { hoverModel.enter(TodoColumn.headID) }
            else if let n = Int(hover.dropFirst()), n < store.active.count { hoverModel.enter(store.active[n].id.uuidString) }
        }
        let noop = TodoActions(add: {}, edit: { _ in }, setStatus: { _, _ in }, delete: { _ in })
        let width: CGFloat = hover == nil ? 140 : 720
        let view = TodoColumn(store: store, hover: hoverModel, pager: Pager(), actions: noop, cards: 8)
            .frame(width: width, height: 900)
            .padding(.trailing, 24)
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("render failed"); exit(1)
        }
        try! png.write(to: URL(fileURLWithPath: path))
        print("wrote \(path)")
    }
}
