import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
if let code = CLI.run(arguments) { exit(code) }

// One app at a time.
let others = NSRunningApplication.runningApplications(withBundleIdentifier: CLI.bundleID)
    .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
if Bundle.main.bundleIdentifier == CLI.bundleID, !others.isEmpty, !MainActor.assumeIsolated({ AppDelegate.quiet }) {
    DistributedNotificationCenter.default().postNotificationName(CLI.showNote, object: nil, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
