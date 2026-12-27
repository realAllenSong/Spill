import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "--selfcheck" { exit(MainActor.assumeIsolated { Updater.selfCheck() }) }
if let code = CLI.run(arguments) { exit(code) }

// Opened from the disk image or Downloads: put itself in Applications and open from there.
if MainActor.assumeIsolated({ Installer.needed() }) { MainActor.assumeIsolated { Installer.run() } }

// One app at a time.
let others = NSRunningApplication.runningApplications(withBundleIdentifier: CLI.bundleID)
    .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    // The copy that has just installed this one is still on its way out.
    .filter { app in !(app.bundleURL.map { url in MainActor.assumeIsolated { Installer.passingThrough(url) } } ?? false) }
if Bundle.main.bundleIdentifier == CLI.bundleID, !others.isEmpty, !MainActor.assumeIsolated({ AppDelegate.quiet }) {
    DistributedNotificationCenter.default().postNotificationName(CLI.showNote, object: nil, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
