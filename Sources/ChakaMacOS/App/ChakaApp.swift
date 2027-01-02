import AppKit
import ChakaKit
import SwiftUI

@main
struct ChakaApp: App {
    @NSApplicationDelegateAdaptor(ChakaAppDelegate.self) private var appDelegate
    @State private var store = AppStore()

    var body: some Scene {
        let l10n = store.l10n

        Window("Chaka", id: "main") {
            ZStack {
                MainWindowHost(store: store, appDelegate: appDelegate)
                HiddenDebugShortcut(appDelegate: appDelegate)
            }
            .frame(minWidth: 380, idealWidth: 396, maxWidth: 450, minHeight: 620, idealHeight: 640, maxHeight: 900)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 396, height: 640)
        .commands {
            CommandGroup(replacing: .appSettings) {
                SettingsCommandButton(store: store, appDelegate: appDelegate)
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

        Window(l10n.text(.settings), id: "settings") {
            ZStack {
                SettingsWindowView(store: store, appDelegate: appDelegate)
                HiddenDebugShortcut(appDelegate: appDelegate)
            }
            .frame(minWidth: 460, idealWidth: 480, maxWidth: 540, minHeight: 420, idealHeight: 450, maxHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 480, height: 450)

        Window(l10n.text(.addTailnetTitle), id: "add-tailnet") {
            AddTailnetView(store: store)
                .frame(minWidth: 380, idealWidth: 400, maxWidth: 440, minHeight: 340, idealHeight: 380, maxHeight: 540)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 400, height: 380)

        Window(l10n.text(.announcementDefaultTitle), id: "announcement") {
            AnnouncementWindowView(store: store)
                .frame(
                    width: store.activeAnnouncement?.resolvedWidth ?? store.state?.announcement?.resolvedWidth ?? 460,
                    height: store.activeAnnouncement?.resolvedHeight ?? store.state?.announcement?.resolvedHeight ?? 540
                )
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 460, height: 540)

        Window(l10n.text(.debugConsoleTitle), id: "debug-console") {
            DebugConsoleWindowView(store: store)
                .frame(minWidth: 680, idealWidth: 780, minHeight: 440, idealHeight: 540)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 780, height: 540)

        // Menu bar popover sharing ChakaSurface with zero embedded sheets.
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

private struct SettingsCommandButton: View {
    let store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(store.l10n.text(.settingsEllipsis)) {
            openWindow(id: "settings")
            appDelegate.activateApp()
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}

private struct HiddenDebugShortcut: View {
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("") {
            openWindow(id: "debug-console")
            appDelegate.activateApp()
        }
        .keyboardShortcut("d", modifiers: [.command, .option])
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
