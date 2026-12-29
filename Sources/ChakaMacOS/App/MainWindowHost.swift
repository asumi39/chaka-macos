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
            guard !appDelegate.isSmokeTest else { return }
            wireDelegate()
            if !appDelegate.isAwaitingInitialSilentSuppression {
                appDelegate.activateApp()
                presentPendingAnnouncementIfNeeded()
            }
        }
        .onChange(of: store.pendingAnnouncement) { _, _ in
            if !appDelegate.isAwaitingInitialSilentSuppression {
                presentPendingAnnouncementIfNeeded()
            }
        }
        .task {
            guard !appDelegate.isSmokeTest else { return }
            wireDelegate()
            await store.start()
            if !appDelegate.isAwaitingInitialSilentSuppression {
                presentPendingAnnouncementIfNeeded()
            }
        }
        .onOpenURL { url in
            Task { await store.handleOpenURL(url) }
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

    private func wireDelegate() {
        appDelegate.onReopen = { openWindow(id: "main") }
        appDelegate.onOpenURL = { url in
            Task { await store.handleOpenURL(url) }
        }
        appDelegate.onTerminate = { store.shutdown() }
        appDelegate.isSilentLaunchEnabled = { store.silentLaunch && store.isBound }
        appDelegate.onLaunch = {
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
