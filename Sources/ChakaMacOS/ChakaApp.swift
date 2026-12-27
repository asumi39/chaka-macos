import AppKit
import ChakaKit
import SwiftUI

@MainActor
final class ChakaAppDelegate: NSObject, NSApplicationDelegate {
    var onReopen: (() -> Void)?
    var onTerminate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            onReopen?()
        }
        NSApp.activate()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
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

private struct MainWindowHost: View {
    let store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(store: store, isPopover: false)
            .onAppear {
                if appDelegate.onReopen == nil {
                    appDelegate.onReopen = { openWindow(id: "main") }
                }
                if appDelegate.onTerminate == nil {
                    appDelegate.onTerminate = { store.shutdown() }
                }
                NSApp.activate()
            }
            .task {
                await store.start()
            }
            .onOpenURL { url in
                Task { await store.handleOpenURL(url) }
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
                openWindow(id: "main")
                NSApp.activate()
            },
            onQuit: {
                store.shutdown()
                NSApplication.shared.terminate(nil)
            }
        )
        .onAppear {
            if appDelegate.onReopen == nil {
                appDelegate.onReopen = { openWindow(id: "main") }
            }
            if appDelegate.onTerminate == nil {
                appDelegate.onTerminate = { store.shutdown() }
            }
        }
        .task {
            await store.start()
        }
    }
}
