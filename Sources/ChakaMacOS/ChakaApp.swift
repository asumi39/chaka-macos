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
        // Place Window BEFORE MenuBarExtra so macOS opens the main window on launch.
        Window("Chaka", id: "main") {
            WindowHost(store: store, appDelegate: appDelegate)
                .frame(minWidth: 360, idealWidth: 390, maxWidth: 460, minHeight: 500, idealHeight: 580)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 390, height: 580)

        MenuBarExtra {
            MenuBarContent(store: store, appDelegate: appDelegate)
        } label: {
            Image(nsImage: TrayIconLoader.image(for: store.trayState))
                .accessibilityLabel("Chaka")
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct WindowHost: View {
    @Bindable var store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MainView(store: store)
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

private struct MenuBarContent: View {
    @Bindable var store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(store.statusSubtitle)
            .font(.caption)

        Divider()

        Button(store.isConnected ? "Disconnect" : "Connect") {
            Task { await store.toggleConnection() }
        }
        .disabled(!store.isBound || store.isBusy)

        if let groups = store.state?.groups, !groups.isEmpty {
            Menu("Nodes") {
                ForEach(groups) { group in
                    Section(group.label) {
                        ForEach(group.nodes) { node in
                            Button {
                                Task { await store.selectNode(node.name) }
                            } label: {
                                if store.state?.selectedNode == node.name {
                                    Text("✓ \(node.name)")
                                } else {
                                    Text(node.name)
                                }
                            }
                        }
                    }
                }
            }
        }

        Menu("Tailnet") {
            Button {
                Task { await store.switchTailnet(id: nil) }
            } label: {
                Text(store.state?.activeTailnetId == nil ? "✓ Off" : "Off")
            }

            if let tailnets = store.state?.tailnets, !tailnets.isEmpty {
                Divider()
                ForEach(tailnets) { ts in
                    Button {
                        Task { await store.switchTailnet(id: ts.id) }
                    } label: {
                        let suffix = ts.driver == .system ? " (System)" : ""
                        let prefix = ts.active ? "✓ " : ""
                        Text("\(prefix)\(ts.name)\(suffix)")
                    }
                }
            }
        }

        Divider()

        Button("Open Chaka") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut("o")

        Button("Quit Chaka") {
            store.shutdown()
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
        .onAppear {
            appDelegate.onReopen = { openWindow(id: "main") }
            appDelegate.onTerminate = { store.shutdown() }
        }
    }
}
