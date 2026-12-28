import ChakaKit
import SwiftUI

struct SettingsWindowView: View {
    @Bindable var store: AppStore
    let appDelegate: ChakaAppDelegate
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    private var l10n: L10n { store.l10n }

    var body: some View {
        ZStack {
            ChakaBackdrop()

            VStack(spacing: 0) {
                headerBar
                    .padding(.leading, 76)
                    .padding(.trailing, ChakaTheme.pageMargin)
                    .frame(height: 36)
                    .background(WindowDragArea())

                tabBar
                    .padding(.horizontal, ChakaTheme.pageMargin)
                    .padding(.top, 4)
                    .padding(.bottom, 10)

                ChakaDivider()

                ScrollView {
                    VStack(spacing: ChakaTheme.sectionGap) {
                        switch store.selectedSettingsTab {
                        case .general:
                            GeneralSettingsTab(store: store)
                        case .network:
                            NetworkSettingsTab(store: store) {
                                openWindow(id: "add-tailnet")
                                appDelegate.activateApp()
                            }
                        case .updates:
                            UpdatesSettingsTab(store: store)
                        case .account:
                            AccountSettingsTab(store: store) {
                                appDelegate.onReopen = { openWindow(id: "main") }
                                appDelegate.showMainWindow()
                                dismiss()
                            }
                        }
                    }
                    .padding(ChakaTheme.pageMargin)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .onExitCommand { dismiss() }
    }

    private var headerBar: some View {
        HStack {
            Text(l10n.text(.settings))
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)
            Spacer()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTabID.allCases) { tab in
                let isSelected = store.selectedSettingsTab == tab
                Button {
                    if reduceMotion {
                        store.selectedSettingsTab = tab
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.selectedSettingsTab = tab
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.systemImage)
                            .font(ChakaFont.captionStrong)
                        Text(tab.title(using: l10n))
                            .font(isSelected ? ChakaFont.metaStrong : ChakaFont.metaMedium)
                            .lineLimit(1)
                        if tab == .updates && store.hasUpdateAttention {
                            Circle()
                                .fill(store.state?.update?.status == .updateRequired ? ChakaTheme.danger : ChakaTheme.cobaltBright)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .foregroundStyle(isSelected ? ChakaTheme.porcelain : ChakaTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                                .fill(ChakaTheme.surfaceHover)
                                .overlay(
                                    RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                                        .strokeBorder(ChakaTheme.hairlineStrong, lineWidth: 1)
                                )
                                .matchedGeometryEffect(id: "settingsTabPill", in: tabNamespace)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .fill(ChakaTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
        )
    }
}
