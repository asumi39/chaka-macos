import AppKit
import ChakaKit
import SwiftUI

@MainActor
final class ChakaAppDelegate: NSObject, NSApplicationDelegate {
    var onLaunch: (() -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onReopen: (() -> Void)?
    var onTerminate: (() -> Void)?
    var isSilentLaunchEnabled: (() -> Bool)?

    let shouldStartSilently: Bool
    private var suppressedInitialWindow = false
    private var windowCloseObserver: NSObjectProtocol?

    override init() {
        self.shouldStartSilently = LaunchPreferences.shouldStartSilently(
            arguments: CommandLine.arguments,
            silentLaunchEnabled: LaunchPreferences.isSilentLaunchEnabled(),
            hasBoundAccountOnDisk: LaunchPreferences.hasPersistedAccount()
        )
        super.init()
    }

    func consumeInitialSilentSuppression() -> Bool {
        guard shouldStartSilently && !suppressedInitialWindow else { return false }
        suppressedInitialWindow = true
        return true
    }

    func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        onReopen?()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if shouldStartSilently {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let window = note.object as? NSWindow, window.title == "Chaka" else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isSilentLaunchEnabled?() ?? false else { return }
                let hasOtherVisible = NSApp.windows.contains { $0 !== window && $0.isVisible && $0.title == "Chaka" }
                if !hasOtherVisible {
                    NSApp.setActivationPolicy(.accessory)
                }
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
        onTerminate?()
    }
}

@main
struct ChakaApp: App {
    @NSApplicationDelegateAdaptor(ChakaAppDelegate.self) private var appDelegate
    @State private var store = AppStore()

    var body: some Scene {
        let l10n = store.l10n

        Window("Chaka", id: "main") {
            MainWindowHost(store: store, appDelegate: appDelegate)
                .frame(minWidth: 370, idealWidth: 390, maxWidth: 440, minHeight: 636, idealHeight: 636, maxHeight: 900)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 390, height: 636)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(l10n.text(.settingsEllipsis)) {
                    store.requestSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(!store.isBound)
            }
            CommandMenu(l10n.text(.menuConnection)) {
                Button(store.isConnected ? l10n.text(.disconnect) : l10n.text(.connect)) {
                    Task { await store.toggleConnection() }
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(!store.isBound || store.isBusy)

                Button(l10n.text(.disconnect)) {
                    Task { await store.disconnectIfConnected() }
                }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!store.isConnected || store.isBusy)

                Divider()

                Button(l10n.text(.menuSmartMode)) {
                    Task { await store.setMode(.rule) }
                }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(!store.isBound || store.isBusy)

                Button(l10n.text(.menuGlobalMode)) {
                    Task { await store.setMode(.global) }
                }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(!store.isBound || store.isBusy)

                Divider()

                Button(l10n.text(.menuRefreshUsage)) {
                    Task { await store.refreshAccount() }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!store.isBound || store.isBusy)
            }
        }

        // Unified popover panel sharing ChakaSurface 1:1 with the Main Window.
        MenuBarExtra {
            PopoverHost(store: store, appDelegate: appDelegate)
                .frame(width: 360, height: 560)
        } label: {
            Image(nsImage: TrayIconLoader.image(for: store.trayState))
                .accessibilityLabel("Chaka")
                .accessibilityValue(store.statusTitle)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct WindowLifecycleAccessor: NSViewRepresentable {
    let appDelegate: ChakaAppDelegate

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            if appDelegate.consumeInitialSilentSuppression() {
                window.alphaValue = 0
                window.orderOut(nil)
                window.close()
                window.alphaValue = 1
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private struct MainWindowHost: View {
    let store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(store: store, isPopover: false)
            .background(WindowLifecycleAccessor(appDelegate: appDelegate))
            .onAppear {
                wireDelegate()
                if !appDelegate.shouldStartSilently {
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .task {
                wireDelegate()
                store.syncLaunchAtLoginIfNeeded()
                await store.start()
            }
            .onOpenURL { url in
                Task { await store.handleOpenURL(url) }
            }
    }

    private func wireDelegate() {
        appDelegate.onReopen = { openWindow(id: "main") }
        appDelegate.onOpenURL = { url in
            Task { await store.handleOpenURL(url) }
        }
        appDelegate.onTerminate = { store.shutdown() }
        appDelegate.isSilentLaunchEnabled = { store.silentLaunch }
        appDelegate.onLaunch = {
            store.syncLaunchAtLoginIfNeeded()
            Task { await store.start() }
        }
    }
}

private struct PopoverHost: View {
    let store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(
            store: store,
            isPopover: true,
            onOpenMainWindow: {
                appDelegate.onReopen = { openWindow(id: "main") }
                appDelegate.showMainWindow()
            },
            onQuit: {
                store.shutdown()
                NSApplication.shared.terminate(nil)
            }
        )
        .onAppear {
            appDelegate.onReopen = { openWindow(id: "main") }
            appDelegate.onOpenURL = { url in
                Task { await store.handleOpenURL(url) }
            }
            appDelegate.onTerminate = { store.shutdown() }
            appDelegate.isSilentLaunchEnabled = { store.silentLaunch }
        }
        .task {
            store.syncLaunchAtLoginIfNeeded()
            await store.start()
        }
    }
}
