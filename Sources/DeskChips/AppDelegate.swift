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
    private var statusItem: NSStatusItem!

    static let width: CGFloat = 120          // 108 px card + 12 px for its shadow
    static let openWidth: CGFloat = 12 + 368 + 12 + 312 + 8   // details + gap + slid-out card

    func applicationDidFinishLaunching(_ note: Notification) {
        panel = ChipPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.acceptsMouseMovedEvents = true
        panel.contentView = FirstClickHostingView(rootView: ChipColumn(store: store, hover: hover, pager: pager))
        hover.onExpand = { [weak self] open in
            self?.expanded = open
            self?.place()
        }
        applyLevel()
        place()
        panel.orderFrontRegardless()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "calendar.badge.clock",
                                           accessibilityDescription: "DeskChips")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.place() }

        store.requestAccess()
    }

    // MARK: Window placement

    private func place() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let w = expanded ? Self.openWidth : Self.width
        let x = settings.side == .right ? vf.maxX - w : vf.minX   // flush to the edge, like the tracker
        panel.setFrame(NSRect(x: x, y: vf.minY + 12, width: w, height: vf.height - 24), display: true)
        panel.invalidateShadow()
    }

    private func applyLevel() {
        panel.level = settings.onTop
            ? .floating
            // Just above the Finder's desktop icons, below every normal window.
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.orderFrontRegardless()
    }

    // MARK: Menu bar

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let count = store.chips.count
        menu.addItem(withTitle: "\(count) upcoming in \(settings.days) days", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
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
