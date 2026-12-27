import AppKit
import SwiftUI

@main
struct ATVControllerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = ControllerModel()

    var body: some Scene {
        MenuBarExtra {
            RemotePanel(model: model)
        } label: {
            Image(systemName: model.connected ? "tv.fill" : "tv")
                .help(model.menuBarHelp)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        BackendProcess.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        BackendProcess.shared.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
