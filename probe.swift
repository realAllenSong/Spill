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
press("Aqx")
// Own items: what this process knows about them, and what a wide spacer does.
NSApplication.shared.setActivationPolicy(.accessory)
let own = NSStatusBar.system.statusItem(withLength: 40); own.button?.title = "Own"; let div = NSStatusBar.system.statusItem(withLength: 8); div.autosaveName = "probeDivider"
RunLoop.main.run(until: Date() + 2)
func mine(_ s: String) { print(s, "own frame", own.button?.window?.frame ?? .zero, "number", own.button?.window?.windowNumber ?? 0, "divider", div.button?.window?.frame ?? .zero, "visible", own.button?.window?.occlusionState.contains(.visible) ?? false) }
mine("start"); bars("with own")
// A real Command-drag with the mouse: Aqx to the left of the leftmost helper.
func drag(_ from: CGPoint, _ to: CGPoint) { let s = CGEventSource(stateID: .hidSystemState)
    func post(_ t: CGEventType, _ p: CGPoint) { let e = CGEvent(mouseEventSource: s, mouseType: t, mouseCursorPosition: p, mouseButton: .left); e?.flags = .maskCommand; e?.post(tap: .cghidEventTap); usleep(25_000) }
    post(.mouseMoved, from); post(.leftMouseDown, from); for i in 1...12 { let f = Double(i) / 12; post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y)) }; usleep(150_000); post(.leftMouseUp, to); usleep(900_000) }
func f(_ n: String) -> CGRect { app(n).flatMap { extras($0.processIdentifier).first }.map(frame) ?? .zero }
let a0 = f("Aqx"), d0 = f("Dqx"); drag(CGPoint(x: a0.midX, y: a0.midY), CGPoint(x: d0.minX - 2, y: d0.midY)); print("drag: Aqx", a0, "->", f("Aqx"), "Dqx", d0, "->", f("Dqx"))
for w in [200.0, 400, 500, 700, 10_000] { div.length = w; RunLoop.main.run(until: Date() + 1.5); mine("divider \(w)"); print("   ", ["Aqx", "Bqx", "Cqx", "Dqx"].map { "\($0) \(f($0).minX)" })
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-R0,0,1024,60", "out/divider-\(Int(w)).png"]; try? p.run(); p.waitUntilExit() }
div.length = 600; RunLoop.main.run(until: Date() + 1.5); for n in ["Aqx", "Bqx", "Cqx", "Dqx"] { press(n) }
if let m = app("MenuBarAgent") { print("== tree with overflow"); tree(AXUIElementCreateApplication(m.processIdentifier)) }
