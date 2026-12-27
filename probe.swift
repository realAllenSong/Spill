// What a program can see and do with menu bar items here. Runs with Accessibility granted.
import AppKit
import ApplicationServices
setbuf(stdout, nil)
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func frame(_ e: AXUIElement) -> CGRect { var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = attr(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return CGRect(origin: p, size: s) }
func pid(_ e: AXUIElement) -> pid_t { var p: pid_t = 0; AXUIElementGetPid(e, &p); return p }
func line(_ e: AXUIElement) -> String { "\(attr(e, kAXRoleAttribute) as? String ?? "?") sub=\(attr(e, kAXSubroleAttribute) as? String ?? "-") id=\(attr(e, "AXIdentifier") as? String ?? "-") title=\(attr(e, kAXTitleAttribute) as? String ?? "-") desc=\(attr(e, kAXDescriptionAttribute) as? String ?? "-") pid=\(pid(e)) \(frame(e))" }
func tree(_ e: AXUIElement, _ d: Int = 0) { if d > 5 { return }; print(String(repeating: "  ", count: d) + line(e)); for k in (attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []) { tree(k, d + 1) } }
func app(_ name: String) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.localizedName == name || $0.bundleURL?.lastPathComponent == name + ".app" } }
func extras(_ p: pid_t) -> [AXUIElement] { guard let b = attr(AXUIElementCreateApplication(p), "AXExtrasMenuBar") else { return [] }; return attr(b as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func bars(_ what: String) { print("--", what); for a in NSWorkspace.shared.runningApplications { for e in extras(a.processIdentifier) { print("  ", a.localizedName ?? "?", line(e)) } } }
print("trusted", AXIsProcessTrusted())
bars("extras of every app")
for n in ["MenuBarAgent", "ControlCenter"] { if let a = app(n) { print("== tree of", n, a.processIdentifier); let e = AXUIElementCreateApplication(a.processIdentifier); for w in (attr(e, kAXWindowsAttribute) as? [AXUIElement] ?? []) { tree(w) }; if n == "MenuBarAgent" { tree(e) } } }
print("== windows at the top"); for w in CGWindowListCopyWindowInfo([.optionAll], 0) as? [[String: Any]] ?? [] { let b = w["kCGWindowBounds"] as! [String: Double]; if b["Y"]! < 5, b["Height"]! < 60 { print("  ", w["kCGWindowOwnerName"] ?? "", w["kCGWindowName"] ?? "", w["kCGWindowNumber"]!, w["kCGWindowLayer"]!, b, w["kCGWindowIsOnscreen"] ?? 0) } }
func log(_ n: String) -> Int { ((try? String(contentsOfFile: "/tmp/bar-\(n).log", encoding: .utf8)) ?? "").components(separatedBy: "open").count - 1 }
func press(_ n: String) { guard let a = app(n), let e = extras(a.processIdentifier).first else { print("press", n, "not found"); return }; let before = log(n), r = AXUIElementPerformAction(e, kAXPressAction as CFString); usleep(900_000); print("press", n, "result", r.rawValue, "menu opened", log(n) > before); let k = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true); k?.post(tap: .cghidEventTap); usleep(500_000) }
// Own items: an icon right of the helpers' left edge, and a divider left of it with helpers dragged beyond it.
NSApplication.shared.setActivationPolicy(.accessory)
func f(_ n: String) -> CGRect { app(n).flatMap { extras($0.processIdentifier).first }.map(frame) ?? .zero }
func drag(_ from: CGPoint, _ to: CGPoint, _ ms: UInt32 = 15) { let s = CGEventSource(stateID: .hidSystemState)
    func post(_ t: CGEventType, _ p: CGPoint) { let e = CGEvent(mouseEventSource: s, mouseType: t, mouseCursorPosition: p, mouseButton: .left); e?.flags = .maskCommand; e?.post(tap: .cghidEventTap); usleep(ms * 1000) }
    post(.mouseMoved, from); post(.leftMouseDown, from); for i in 1...8 { let f = Double(i) / 8; post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y)) }; usleep(80_000); post(.leftMouseUp, to); RunLoop.main.run(until: Date() + 0.8) }
let div = NSStatusBar.system.statusItem(withLength: 8); div.autosaveName = "probeDivider"; RunLoop.main.run(until: Date() + 1.5)
let H = NSScreen.screens[0].frame.height
func d() -> CGRect { let r = div.button?.window?.frame ?? .zero; return CGRect(x: r.minX, y: H - r.maxY, width: r.width, height: r.height) }
func shot(_ n: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-R0,0,1024,40", "out/\(n).png"]; try? p.run(); p.waitUntilExit() }
func slots() -> String { guard let m = app("MenuBarAgent") else { return "-" }; return ((attr(AXUIElementCreateApplication(m.processIdentifier), kAXWindowsAttribute) as? [AXUIElement])?.first).map { w in (attr(w, kAXChildrenAttribute) as? [AXUIElement] ?? []).map { s in let k = (attr(s, kAXChildrenAttribute) as? [AXUIElement])?.first; return "\(k.map { attr($0, kAXTitleAttribute) as? String ?? "?" } ?? "none")/\(k.map(pid) ?? 0)@\(Int(frame(s).minX))+\(Int(frame(s).width))" }.joined(separator: " ") } ?? "-" }
func now(_ s: String) { print(s, "divider", d(), ["Aqx", "Bqx", "Cqx", "Dqx"].map { "\($0)@\(Int(f($0).minX))" }, "\n     slots", slots()); shot(s.replacingOccurrences(of: " ", with: "-")) }
now("0 start")
let a = f("Aqx"); drag(CGPoint(x: a.midX, y: 15), CGPoint(x: d().minX - 3, y: 15)); now("1 Aqx left of divider")
for w in [100.0, 200, 300, 400, 450, 505, 520, 600, 1000, 10_000] { div.length = w; RunLoop.main.run(until: Date() + 1.2); now("2 divider \(Int(w))") }
for w in [505.0, 600, 10_000] { div.length = w; RunLoop.main.run(until: Date() + 1.2); print("with divider", w); press("Aqx"); shot("3-press-\(Int(w))"); press("Bqx"); now("3 after press \(Int(w))") }
if let e = app("Aqx").flatMap({ extras($0.processIdentifier).first }) { let r = AXUIElementPerformAction(e, kAXPressAction as CFString); usleep(700_000); shot("4-menu-open"); let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "out/4-menu-open-full.png"]; try? p.run(); p.waitUntilExit(); print("open", r.rawValue); CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)?.post(tap: .cghidEventTap) }
div.length = 8; RunLoop.main.run(until: Date() + 1.5); now("5 divider small again")
let b = f("Aqx"); drag(CGPoint(x: b.midX, y: 15), CGPoint(x: d().maxX + 3, y: 15)); now("6 Aqx dragged back")
var t = Date(); _ = slots(); print("slots take", Int(Date().timeIntervalSince(t) * 1000), "ms"); t = Date(); var n = 0; for a in NSWorkspace.shared.runningApplications { n += 1; _ = extras(a.processIdentifier) }; print("extras of", n, "apps take", Int(Date().timeIntervalSince(t) * 1000), "ms")
