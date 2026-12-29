import AppKit
import ChakaKit
import Darwin

@MainActor
final class ChakaAppDelegate: NSObject, NSApplicationDelegate {
    var onLaunch: (() -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onReopen: (() -> Void)?
    var onTerminate: (() -> Void)?
    var isSilentLaunchEnabled: (() -> Bool)?

    let isSmokeTest: Bool
    let shouldStartSilently: Bool
    private(set) var isAwaitingInitialSilentSuppression: Bool
    private var suppressedInitialWindow = false
    private var windowCloseObserver: NSObjectProtocol?
    private var powerOffObserver: NSObjectProtocol?

    override init() {
        let smoke = CommandLine.arguments.contains("--smoke-test")
        self.isSmokeTest = smoke
        if smoke {
            self.shouldStartSilently = true
            self.isAwaitingInitialSilentSuppression = true
        } else {
            let hasBoundAccount = LaunchPreferences.hasPersistedAccount()
            let silent = LaunchPreferences.shouldStartSilently(
                arguments: CommandLine.arguments,
                silentLaunchEnabled: LaunchPreferences.isSilentLaunchEnabled(hasBoundAccount: hasBoundAccount),
                hasBoundAccountOnDisk: hasBoundAccount
            )
            self.shouldStartSilently = silent
            self.isAwaitingInitialSilentSuppression = silent
        }
        super.init()
    }

    func consumeInitialSilentSuppression() -> Bool {
        guard shouldStartSilently && !suppressedInitialWindow else { return false }
        suppressedInitialWindow = true
        isAwaitingInitialSilentSuppression = false
        return true
    }

    func activateApp() {
        isAwaitingInitialSilentSuppression = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showMainWindow() {
        isAwaitingInitialSilentSuppression = false
        NSApp.setActivationPolicy(.regular)
        onReopen?()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if isSmokeTest {
            NSApp.setActivationPolicy(.accessory)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                if TrayIconLoader.verifyBundledIcons() {
                    fputs("Smoke test OK: loaded all bundled tray icons from Bundle.main\n", stdout)
                    fflush(stdout)
                    Darwin._exit(0)
                } else {
                    fputs("Smoke test FAILED: bundled tray icons missing in Bundle.main\n", stderr)
                    fflush(stderr)
                    Darwin._exit(2)
                }
            }
            return
        }

        if shouldStartSilently {
            NSApp.setActivationPolicy(.accessory)
        } else {
            activateApp()
        }

        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let closing = note.object as? NSWindow,
                  closing.level == .normal else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isSilentLaunchEnabled?() ?? false else { return }
                let hasRemainingAppWindow = NSApp.windows.contains { win in
                    win !== closing &&
                        win.isVisible &&
                        win.level == .normal &&
                        win.canBecomeMain &&
                        !win.title.isEmpty
                }
                if !hasRemainingAppWindow {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
        }
        powerOffObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onTerminate?()
            }
        }
        onLaunch?()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            onOpenURL?(url)
        }
        showMainWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let windowCloseObserver {
            NotificationCenter.default.removeObserver(windowCloseObserver)
            self.windowCloseObserver = nil
        }
        if let powerOffObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(powerOffObserver)
            self.powerOffObserver = nil
        }
        onTerminate?()
    }
}
