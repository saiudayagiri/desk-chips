import AppKit
import EventKit
import ServiceManagement
import SwiftUI

/// A panel that never steals focus from the app you're working in.
/// Takes the first click even though DeskChips is never the active app.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class ChipPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = CalendarStore()
    private let hover = HoverModel()
    private let pager = Pager()
    private var expanded = false
    private let settings = Settings.shared
    private var panel: ChipPanel!
    private lazy var alerter = Alerter(store: store)
    /// After a chime, the chips float over other apps until this time (the meeting's start).
    private var raisedUntil = Date.distantPast
    private var statusItem: NSStatusItem!

    // The to-do column: its own panel on the opposite edge.
    private let todos = TodoStore()
    private let todoHover = HoverModel()
    private let todoPager = Pager()
    private var todoExpanded = false
    private var todoPanel: ChipPanel!
    private lazy var editor = TodoEditor(store: todos)

    static let width: CGFloat = 120          // 108 px card + 12 px for its shadow
    static let openWidth: CGFloat = 12 + 368 + 12 + 312 + 8   // details + gap + slid-out card

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.mainMenu = Self.editMenu()
        panel = Self.makePanel()
        panel.contentView = FirstClickHostingView(rootView: ChipColumn(store: store, hover: hover, pager: pager))
        hover.onExpand = { [weak self] open in
            self?.expanded = open
            self?.place()
        }
        todoPanel = Self.makePanel()
        let actions = TodoActions(
            add: { [weak self] in self?.editor.open(nil) },
            edit: { [weak self] id in self?.editor.open(id) },
            setStatus: { [weak self] id, status in self?.todos.setStatus(id, status) },
            delete: { [weak self] id in
                self?.todoHover.confirmingDelete = nil
                self?.todos.delete(id)
            })
        todoPanel.contentView = FirstClickHostingView(rootView:
            TodoColumn(store: todos, hover: todoHover, pager: todoPager, actions: actions))
        todoHover.onExpand = { [weak self] open in
            self?.todoExpanded = open
            self?.place()
        }
        applyLevel()
        place()
        panel.orderFrontRegardless()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Self.menuBarIcon()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.place() }

        alerter.onAlert = { [weak self] chip in self?.raise(until: chip.start) }
        store.requestAccess()
    }

    private static func makePanel() -> ChipPanel {
        let p = ChipPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        p.acceptsMouseMovedEvents = true
        return p
    }

    /// DeskChips has no visible menu bar of its own, but the editor still needs
    /// copy, paste, undo and close to work from the keyboard.
    private static func editMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let app = NSMenu()
        app.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appItem.submenu = app
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }

    /// Brings the chips in front of every window until the meeting starts.
    private func raise(until start: Date) {
        raisedUntil = start.addingTimeInterval(60)
        pager.start = 0
        applyLevel()
        Timer.scheduledTimer(withTimeInterval: max(raisedUntil.timeIntervalSinceNow, 1), repeats: false) { [weak self] _ in
            self?.applyLevel()
        }
    }

    /// The DeskChips mark for the menu bar: a solid chip over a dashed one.
    /// A template image, so macOS colours it for light and dark menu bars.
    static func menuBarIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            NSBezierPath(roundedRect: NSRect(x: 2, y: 2.5, width: 14, height: 6), xRadius: 1.8, yRadius: 1.8).fill()
            let lower = NSBezierPath(roundedRect: NSRect(x: 2.65, y: 10.65, width: 12.7, height: 4.7), xRadius: 1.5, yRadius: 1.5)
            lower.lineWidth = 1.3
            lower.setLineDash([2.2, 1.3], count: 2, phase: 0)
            lower.stroke()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "DeskChips"
        return img
    }

    // MARK: Window placement

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let w = expanded ? Self.openWidth : Self.width
        let x = settings.side == .right ? vf.maxX - w : vf.minX   // flush to the edge, like the tracker
        panel.setFrame(NSRect(x: x, y: vf.minY + 12, width: w, height: vf.height - 24), display: true)
        panel.invalidateShadow()

        // To-dos go on the other edge.
        let tw = todoExpanded ? Self.openWidth : Self.width
        let tx = settings.side == .right ? vf.minX : vf.maxX - tw
        todoPanel.setFrame(NSRect(x: tx, y: vf.minY + 12, width: tw, height: vf.height - 24), display: true)
        if settings.showTodos { todoPanel.orderFrontRegardless() } else { todoPanel.orderOut(nil) }
    }

    private func applyLevel() {
        panel.level = settings.onTop || Date() < raisedUntil
            ? .floating
            // Just above the Finder's desktop icons, below every normal window.
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.orderFrontRegardless()
        todoPanel.level = settings.onTop ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        if settings.showTodos { todoPanel.orderFrontRegardless() }
    }

    // MARK: Menu bar

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let count = store.chips.count
        menu.addItem(withTitle: "\(count) upcoming in \(settings.days) days", action: nil, keyEquivalent: "")
        if settings.showTodos {
            menu.addItem(withTitle: "\(todos.active.count) to-dos open", action: nil, keyEquivalent: "")
        }
        if let problem = todos.problem { menu.addItem(withTitle: problem, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        menu.addItem(item("New to-do…", #selector(newTodo), key: "n"))
        menu.addItem(item("Refresh", #selector(refresh), key: "r"))

        let range = NSMenu()
        for d in [7, 14, 30, 60, 90] {
            let i = item("\(d) days", #selector(setDays(_:)))
            i.tag = d
            i.state = settings.days == d ? .on : .off
            range.addItem(i)
        }
        menu.addItem(submenu("Show next", range))
        let per = NSMenu()
        for n in [4, 6, 8, 10] {
            let i = item("\(n) chips", #selector(setPerPage(_:)))
            i.tag = n
            i.state = settings.perPage == n ? .on : .off
            per.addItem(i)
        }
        menu.addItem(submenu("Chips at once", per))
        menu.addItem(submenu("Calendars", calendarsMenu()))
        menu.addItem(submenu(settings.alertMinutes > 0 ? "Sound: \(settings.alertMinutes) min before" : "Sound: off", soundMenu()))
        menu.addItem(submenu("To-dos", todoMenu()))
        menu.addItem(.separator())

        let top = item("Always on top", #selector(toggleTop))
        top.state = settings.onTop ? .on : .off
        menu.addItem(top)
        let left = item("Show on left edge", #selector(toggleSide))
        left.state = settings.side == .left ? .on : .off
        menu.addItem(left)
        let login = item("Launch at login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        let hiddenCount = settings.hiddenItems.count + settings.hiddenTitles.count
        if hiddenCount > 0 {
            let back = NSMenu()
            back.addItem(withTitle: "Click to show again", action: nil, keyEquivalent: "")
            for title in settings.hiddenTitles.sorted() {
                let i = item("All named “\(title)”", #selector(unhideTitle(_:)))
                i.representedObject = title
                back.addItem(i)
            }
            for (id, title) in settings.hiddenItems.sorted(by: { $0.value < $1.value }) {
                let i = item(title, #selector(unhideItem(_:)))
                i.representedObject = id
                back.addItem(i)
            }
            menu.addItem(submenu("Hidden (\(hiddenCount))", back))
        }
        menu.addItem(item("Open Calendar", #selector(openCalendar)))
        menu.addItem(item("Quit DeskChips", #selector(quit), key: "q"))
    }

    private func calendarsMenu() -> NSMenu {
        let m = NSMenu()
        let groups: [(String, [EKCalendar])] = [("Calendars", store.eventCalendars),
                                                ("Reminders", store.reminderCalendars)]
        for (heading, cals) in groups where !cals.isEmpty {
            if m.numberOfItems > 0 { m.addItem(.separator()) }
            m.addItem(withTitle: heading, action: nil, keyEquivalent: "")
            for cal in cals.sorted(by: { ($0.source.title, $0.title) < ($1.source.title, $1.title) }) {
                let i = item("\(cal.title)  — \(cal.source.title)", #selector(toggleCalendar(_:)))
                i.representedObject = cal.calendarIdentifier
                i.state = settings.hidden.contains(cal.calendarIdentifier) ? .off : .on
                i.image = swatch(cal.color ?? .gray)
                m.addItem(i)
            }
        }
        if m.numberOfItems == 0 { m.addItem(withTitle: "No access yet", action: nil, keyEquivalent: "") }
        return m
    }

    private func soundMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "Play a chime before each meeting", action: nil, keyEquivalent: "")
        let off = item("Off", #selector(setAlertMinutes(_:)))
        off.tag = 0
        off.state = settings.alertMinutes == 0 ? .on : .off
        m.addItem(off)
        for n in Alerter.leads {
            let i = item(n == 1 ? "1 minute before" : "\(n) minutes before", #selector(setAlertMinutes(_:)))
            i.tag = n
            i.state = settings.alertMinutes == n ? .on : .off
            m.addItem(i)
        }
        m.addItem(.separator())
        m.addItem(withTitle: "Chime", action: nil, keyEquivalent: "")
        for name in Alerter.sounds {
            let i = item(name, #selector(setAlertSound(_:)))
            i.representedObject = name
            i.state = settings.alertSound == name ? .on : .off
            m.addItem(i)
        }
        return m
    }

    private func todoMenu() -> NSMenu {
        let m = NSMenu()
        let show = item("Show to-dos on the \(settings.side == .right ? "left" : "right") edge", #selector(toggleTodos))
        show.state = settings.showTodos ? .on : .off
        m.addItem(show)
        m.addItem(item("New to-do…", #selector(newTodo)))
        m.addItem(item("Show the to-do file", #selector(revealTodoFile)))
        let closed = todos.closedList
        m.addItem(.separator())
        if closed.isEmpty {
            m.addItem(withTitle: "Closed to-dos show here", action: nil, keyEquivalent: "")
        } else {
            m.addItem(withTitle: "Closed (\(closed.count)): click one to reopen it", action: nil, keyEquivalent: "")
            for t in closed.prefix(30) {
                let when = (t.closed ?? t.updated).formatted(.dateTime.day().month(.abbreviated))
                let i = item("\(t.title)  — \(when)", #selector(reopenTodo(_:)))
                i.representedObject = t.id.uuidString
                m.addItem(i)
            }
            if closed.count > 30 {
                m.addItem(withTitle: "\(closed.count - 30) older ones are in the to-do file", action: nil, keyEquivalent: "")
            }
        }
        return m
    }

    @objc private func toggleTodos() {
        settings.showTodos.toggle()
        place()
    }

    @objc private func newTodo() {
        if !settings.showTodos { settings.showTodos = true; place() }
        editor.open(nil)
    }

    @objc private func reopenTodo(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? String, let id = UUID(uuidString: s) else { return }
        todos.setStatus(id, .open)
    }

    @objc private func revealTodoFile() {
        if FileManager.default.fileExists(atPath: todos.file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([todos.file])
        } else {
            NSWorkspace.shared.open(todos.file.deletingLastPathComponent().deletingLastPathComponent())
        }
    }

    @objc private func setAlertMinutes(_ sender: NSMenuItem) {
        settings.alertMinutes = sender.tag
    }

    @objc private func setAlertSound(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        settings.alertSound = name
        Alerter.play(name)   // let the person hear what they picked
    }

    private func item(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        i.target = self
        return i
    }

    private func submenu(_ title: String, _ sub: NSMenu) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.submenu = sub
        return i
    }

    private func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r).fill()
            return true
        }
    }

    // MARK: Actions

    @objc private func refresh() { store.reload() }

    @objc private func setPerPage(_ sender: NSMenuItem) {
        settings.perPage = sender.tag
        pager.start = 0
    }

    @objc private func setDays(_ sender: NSMenuItem) {
        settings.days = sender.tag
        pager.start = 0
        store.reload()
    }

    @objc private func toggleCalendar(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if settings.hidden.contains(id) { settings.hidden.remove(id) } else { settings.hidden.insert(id) }
        store.reload()
    }

    @objc private func toggleTop() {
        settings.onTop.toggle()
        applyLevel()
    }

    @objc private func toggleSide() {
        settings.side = settings.side == .right ? .left : .right
        place()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func unhideTitle(_ sender: NSMenuItem) {
        guard let title = sender.representedObject as? String else { return }
        store.unhideTitle(title)
    }

    @objc private func unhideItem(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        store.unhideItem(id)
    }

    @objc private func openCalendar() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
