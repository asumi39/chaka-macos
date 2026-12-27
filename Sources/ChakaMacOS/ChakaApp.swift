import AppKit
import ChakaKit
import SwiftUI

final class ChakaAppDelegate: NSObject, NSApplicationDelegate {
    var onReopen: (() -> Void)?
    var onTerminate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            onReopen?()
        }
        NSApp.activate(ignoringOtherApps: true)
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
        Window("Chaka", id: "main") {
            MainWindowHost(store: store, appDelegate: appDelegate)
                .frame(minWidth: 370, idealWidth: 390, maxWidth: 440, minHeight: 560, idealHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 390, height: 640)

        // Unified popover panel sharing ChakaSurface 1:1 with the Main Window.
        MenuBarExtra {
            PopoverHost(store: store, appDelegate: appDelegate)
                .frame(width: 360, height: 560)
        } label: {
            Image(nsImage: TrayIconLoader.image(for: store.trayState))
                .accessibilityLabel("Chaka")
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MainWindowHost: View {
    @Bindable var store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(store: store, isPopover: false)
            .onAppear {
                appDelegate.onReopen = { openWindow(id: "main") }
                appDelegate.onTerminate = { store.shutdown() }
                NSApp.activate(ignoringOtherApps: true)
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
    @Bindable var store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(
            store: store,
            isPopover: true,
            onOpenMainWindow: {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            },
            onQuit: {
                store.shutdown()
                NSApplication.shared.terminate(nil)
            }
        )
        .onAppear {
            appDelegate.onReopen = { openWindow(id: "main") }
            appDelegate.onTerminate = { store.shutdown() }
        }
    }
}
