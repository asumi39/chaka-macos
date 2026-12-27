import AppKit
import ChakaKit
import SwiftUI

@main
struct ChakaApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(store: store)
        } label: {
            Image(nsImage: TrayIconLoader.image(for: store.trayState))
                .accessibilityLabel("Chaka")
        }
        .menuBarExtraStyle(.menu)

        Window("Chaka", id: "main") {
            MainView(store: store)
                .frame(minWidth: 360, idealWidth: 390, maxWidth: 460, minHeight: 500, idealHeight: 580)
                .task {
                    await store.start()
                }
                .onOpenURL { url in
                    Task { await store.handleOpenURL(url) }
                }
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 390, height: 580)
    }
}

private struct MenuBarContent: View {
    @Bindable var store: AppStore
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
    }
}
