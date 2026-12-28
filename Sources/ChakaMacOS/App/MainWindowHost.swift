import AppKit
import ChakaKit
import SwiftUI

struct MainWindowHost: View {
    let store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ChakaSurface(
            store: store,
            isPopover: false,
            onOpenSettings: { tab in
                store.openSettings(tab: tab)
                openWindow(id: "settings")
                appDelegate.activateApp()
            },
            onOpenAddTailnet: {
                openWindow(id: "add-tailnet")
                appDelegate.activateApp()
            }
        )
        .background(WindowLifecycleAccessor(appDelegate: appDelegate))
        .onAppear {
            wireDelegate()
            if !appDelegate.shouldStartSilently {
                appDelegate.activateApp()
                presentPendingAnnouncementIfNeeded()
            }
        }
        .onChange(of: store.pendingAnnouncement) { _, _ in
            if !appDelegate.shouldStartSilently {
                presentPendingAnnouncementIfNeeded()
            }
        }
        .task {
            wireDelegate()
            store.syncLaunchAtLoginIfNeeded()
            await store.start()
            if !appDelegate.shouldStartSilently {
                presentPendingAnnouncementIfNeeded()
            }
        }
        .onOpenURL { url in
            Task { await store.handleOpenURL(url) }
        }
    }

    private func presentPendingAnnouncementIfNeeded() {
        guard store.claimPendingAnnouncement() != nil else { return }
        openWindow(id: "announcement")
        appDelegate.activateApp()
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
