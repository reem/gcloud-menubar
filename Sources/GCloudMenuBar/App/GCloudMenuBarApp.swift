import AppKit
import SwiftUI

@main
struct GCloudMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            GCloudMenuView(store: delegate.store)
                .onAppear { delegate.store.check(ifOlderThan: 60) }
        } label: {
            MenuBarIcon(store: delegate.store)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = GCloudStatusStore(service: GCloudService())
    private var timer: Timer?
    private lazy var statusWindow: NSWindow = {
        let controller = NSHostingController(rootView: GCloudMenuView(store: store))
        controller.title = "Google Cloud"
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        return window
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        store.check()
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.store.check(ifOlderThan: 60) }
        }
        timer?.tolerance = 60
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil
        )
        if !CommandLine.arguments.contains("--background") {
            showStatusWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showStatusWindow()
        return false
    }

    private func showStatusWindow() {
        store.check(ifOlderThan: 60)
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        statusWindow.makeKeyAndOrderFront(nil)
    }

    @objc private func didWake(_ notification: Notification) {
        store.check(ifOlderThan: 60)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        timer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        Task {
            await store.stop()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

private struct MenuBarIcon: View {
    @ObservedObject var store: GCloudStatusStore

    private var symbol: String {
        if store.signingIn != nil { return "arrow.triangle.2.circlepath.icloud" }
        if store.status.needsSignIn { return "exclamationmark.icloud.fill" }
        if store.status.cli == .ready && store.status.adc == .ready { return "checkmark.icloud.fill" }
        return store.checkedAt == nil ? "cloud" : "icloud.slash"
    }

    var body: some View {
        Image(systemName: symbol)
            .accessibilityLabel("Google Cloud")
            .accessibilityValue(summary)
            .help(summary)
    }

    private var summary: String {
        if let credential = store.signingIn { return "\(credential.title) sign-in in progress" }
        return "gcloud CLI — \(store.status.cli.label)\nApplication Default — \(store.status.adc.label)"
    }
}
