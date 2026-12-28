import AppKit
import ChakaKit
import SwiftUI

struct PopoverHost: View {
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
            onOpenSettings: { tab in
                store.openSettings(tab: tab)
                openWindow(id: "settings")
                appDelegate.activateApp()
            },
            onOpenAddTailnet: {
                openWindow(id: "add-tailnet")
                appDelegate.activateApp()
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
            presentPendingAnnouncementIfNeeded()
        }
        .onChange(of: store.pendingAnnouncement) { _, _ in
            presentPendingAnnouncementIfNeeded()
        }
        .task {
            store.syncLaunchAtLoginIfNeeded()
            await store.start()
            presentPendingAnnouncementIfNeeded()
        }
    }

    private func presentPendingAnnouncementIfNeeded() {
        guard store.claimPendingAnnouncement() != nil else { return }
        appDelegate.activateApp()
        openWindow(id: "announcement")
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
