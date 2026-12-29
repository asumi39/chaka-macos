import ChakaKit
import SwiftUI

/// Unified Chaka experience shared 1:1 between the Main Window and the Menu Bar Popover.
/// Uses dedicated native utility windows for Settings and Add Tailnet (zero embedded sheets).
struct ChakaSurface: View {
    let store: AppStore
    var isPopover: Bool = false
    var onOpenMainWindow: (() -> Void)? = nil
    var onOpenSettings: (SettingsTabID?) -> Void
    var onOpenAddTailnet: () -> Void
    var onQuit: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ChakaBackdrop()

            VStack(spacing: 0) {
                SurfaceTopBar(
                    store: store,
                    isPopover: isPopover,
                    onOpenMainWindow: onOpenMainWindow,
                    onOpenSettings: { onOpenSettings(nil) },
                    onQuit: onQuit
                )

                contentBody
            }
            .ignoresSafeArea(.container, edges: isPopover ? [] : .top)
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch store.bootstrapPhase {
        case .loading where store.state == nil:
            BootstrapLoadingView(l10n: store.l10n)
        case .failed(let message) where store.state == nil:
            BootstrapErrorView(l10n: store.l10n, message: message) {
                Task { await store.start(force: true) }
            }
        default:
            if store.isBound {
                dashboardView
            } else {
                SignInView(store: store)
            }
        }
    }

    private var dashboardView: some View {
        let hPad = ChakaTheme.pageMargin
        let vGap: CGFloat = isPopover ? 8 : 10

        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    // 1. Sole elevated card on the Dashboard: Hero Connection Deck
                    HeroCoreView(
                        l10n: store.l10n,
                        trayState: store.trayState,
                        title: store.statusTitle,
                        subtitle: store.statusSubtitle,
                        activeTailnetName: store.activeTailnetName,
                        activeDelay: store.activeLineDelay,
                        isConnected: store.isConnected,
                        isBusy: store.isBusy || store.isBootstrapping
                    ) {
                        Task { await store.toggleConnection() }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, isPopover ? 2 : 4)

                    // 2. Single priority banner slot (Required Update > Error > Optional Update)
                    PriorityBannerView(store: store)
                        .padding(.horizontal, hPad)
                        .padding(.top, hasBanner ? 8 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: hasBanner)

                    // 3. De-boxed flat usage & 14-day telemetry band
                    if let account = store.state?.account {
                        TrafficSparklineCard(
                            l10n: store.l10n,
                            account: account,
                            isBusy: store.isBusy
                        ) {
                            Task { await store.refreshAccount() }
                        }
                        .padding(.horizontal, hPad)
                        .padding(.top, vGap)
                    }

                    ChakaDivider()
                        .padding(.horizontal, hPad)
                        .padding(.vertical, isPopover ? 5 : 6)

                    // 4. De-boxed flat Tailnet switcher strip
                    TailnetStripView(
                        store: store,
                        isPopover: isPopover,
                        onOpenAddTailnet: onOpenAddTailnet,
                        onManageTailnets: { onOpenSettings(.network) }
                    )
                    .padding(.horizontal, hPad)

                    ChakaDivider()
                        .padding(.horizontal, hPad)
                        .padding(.vertical, isPopover ? 5 : 6)

                    // 5. De-boxed flat Raycast/Apple-style grouped Lines list
                    NodeListSection(store: store)
                        .padding(.top, 2)
                        .padding(.bottom, 8)
                }
            }
            .scrollIndicators(.automatic)

            // 6. Calibrated 28pt-parity mode & tunnel footer bar
            ControlFooterBar(store: store, isPopover: isPopover)
        }
    }

    private var hasBanner: Bool {
        if let update = store.visibleUpdateBanner {
            if update.status == .updateRequired || update.status == .updateAvailable {
                return true
            }
        }
        if store.helperNeedsUpgrade, store.helperInfo != nil {
            return true
        }
        return store.visibleError != nil
    }
}
