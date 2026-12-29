import ChakaKit
import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var store: AppStore
    @State private var launchAtLoginDraft: Bool = false
    @State private var langHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { store.l10n }

    var body: some View {
        VStack(alignment: .leading, spacing: ChakaTheme.sectionGap) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.text(.appearanceSection))
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(ChakaTheme.faint)
                    .padding(.horizontal, 2)

                ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                    HStack {
                        Text(l10n.text(.language))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Spacer()
                        Menu {
                            ForEach(AppLanguage.allCases) { lang in
                                Button {
                                    store.language = lang
                                } label: {
                                    HStack {
                                        Text(lang.nativeLabel(in: store.locale))
                                        if store.language == lang {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(store.language.nativeLabel(in: store.locale))
                                    .font(ChakaFont.metaMedium)
                                    .foregroundStyle(ChakaTheme.porcelain)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(ChakaTheme.faint)
                            }
                            .padding(.horizontal, 10)
                            .frame(width: 148, height: ChakaTheme.controlHeight)
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .fill(langHovered ? ChakaTheme.surfaceHover : ChakaTheme.canvas)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .strokeBorder(ChakaTheme.hairlineStrong, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .onHover { langHovered = $0 }
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: langHovered)
                        .accessibilityLabel(l10n.text(.language))
                        .accessibilityValue(store.language.nativeLabel(in: store.locale))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.text(.startupSection))
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(ChakaTheme.faint)
                    .padding(.horizontal, 2)

                ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                    VStack(spacing: 12) {
                        SettingsToggleRow(
                            title: l10n.text(.launchAtLogin),
                            subtitle: l10n.text(.launchAtLoginSubtitle),
                            isOn: $launchAtLoginDraft
                        )
                        .onChange(of: launchAtLoginDraft) { _, newVal in
                            guard newVal != store.launchAtLogin else { return }
                            store.setLaunchAtLogin(newVal)
                            if launchAtLoginDraft != store.launchAtLogin {
                                launchAtLoginDraft = store.launchAtLogin
                            }
                        }

                        ChakaDivider()

                        SettingsToggleRow(
                            title: l10n.text(.silentLaunch),
                            subtitle: l10n.text(.silentLaunchSubtitle),
                            isOn: $store.silentLaunch
                        )

                        if let err = store.launchAtLoginError, !err.isEmpty {
                            Text(err)
                                .font(ChakaFont.caption)
                                .foregroundStyle(ChakaTheme.danger)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .onAppear {
            launchAtLoginDraft = store.launchAtLogin
        }
        .onChange(of: store.launchAtLogin) { _, newVal in
            if launchAtLoginDraft != newVal {
                launchAtLoginDraft = newVal
            }
        }
    }
}
