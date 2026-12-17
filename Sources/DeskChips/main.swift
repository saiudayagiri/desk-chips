import AppKit

let args = CommandLine.arguments
if args.count > 2, args[1] == "--preview-todos" {
    MainActor.assumeIsolated { Preview.renderTodos(to: args[2], hover: args.count > 3 ? args[3] : nil) }
    exit(0)
}
if args.count > 2, args[1] == "--preview" {
    MainActor.assumeIsolated {
        Preview.render(to: args[2], first: args.count > 3 ? Int(args[3]) ?? 0 : 0, hoverID: args.count > 4 ? args[4] : nil)
    }
    exit(0)
}

// Builds before 0.1.0 used the id dev.local.deskchips; carry their settings over once.
if let id = Bundle.main.bundleIdentifier, id != "dev.local.deskchips",
   UserDefaults.standard.persistentDomain(forName: id)?.isEmpty ?? true,
   let old = UserDefaults.standard.persistentDomain(forName: "dev.local.deskchips"), !old.isEmpty {
    UserDefaults.standard.setPersistentDomain(old, forName: id)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
