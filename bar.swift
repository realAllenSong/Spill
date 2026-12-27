// A menu bar item that writes down when its menu opens. Its name is the bundle's name.
import AppKit
final class Item: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Item"
    var item: NSStatusItem!
    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = name; item.button?.setAccessibilityLabel(name)
        let menu = NSMenu(); menu.addItem(withTitle: "Hello from \(name)", action: nil, keyEquivalent: ""); menu.delegate = self; item.menu = menu
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
            try? "\(item.button?.window?.windowNumber ?? -999)".write(toFile: "/tmp/win-\(name).log", atomically: true, encoding: .utf8)
        }
    }
    func note(_ s: String) {
        let url = URL(fileURLWithPath: "/tmp/bar-\(name).log")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + s + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
    func menuWillOpen(_ m: NSMenu) { note("open") }
    func menuDidClose(_ m: NSMenu) { note("close") }
}
let app = NSApplication.shared; let d = Item(); app.delegate = d; app.setActivationPolicy(.accessory); app.run()
