#if os(macOS)
import AppKit
#if !APP_STORE
import AppUpdater
#endif

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Tests run inside the app. They must not update it, report analytics, or clear
    /// the archives of a copy that is in use.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isRunningTests else { return }
        // Clear archives left behind by a crash or force quit.
        DataLoader.removeExtractedArchives()
        #if !APP_STORE
        updates.start()
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !Self.isRunningTests else { return }
        DataLoader.removeExtractedArchives()
    }

    #if !APP_STORE
    let updates = AppUpdateController(owner: "jorisnoo", repo: "RealExporter")

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        updates.applicationShouldTerminate(sender)
    }
    #endif
}
#endif
