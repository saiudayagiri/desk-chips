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
        let colors: [NSColor] = [.systemBlue, .systemGreen, .systemOrange, .systemPurple]
        let rows: [(String, Int, Int, Int)] = [
            ("Teja review", 0, 23, 30), ("Aman update", 0, 23, 50),
            ("Mahendra sync", 1, 10, 0), ("Prassu lunch", 1, 13, 0), ("Swathi coffee", 1, 17, 30),
            ("Ratnasri demo", 2, 10, 0), ("Kishore's farewell", 3, 12, 0), ("Prahlad trip", 5, 9, 0),
        ]
        let chips = rows.enumerated().map { i, r in
            Chip(id: "p\(i)", kind: .event, title: r.0, calendarName: "Work", calendarColor: colors[i % 4],
                 start: at(r.1, r.2, r.3), end: at(r.1, r.2 + 1, r.3), allDay: false, itemIdentifier: "p\(i)")
        }
        let soon = Chip(id: "soon", kind: .event, title: "Tiru catch-up", calendarName: "Work", calendarColor: .systemRed,
                        start: Date().addingTimeInterval(40 * 60), end: Date().addingTimeInterval(70 * 60),
                        allDay: false, itemIdentifier: "soon",
                        notes: "Go over the launch checklist with Yatharth.", meetingURL: URL(string: "https://meet.example.com/abc-defg-hij"))
        let store = CalendarStore()
        store.showSample(([soon] + chips).sorted { $0.start < $1.start })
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
