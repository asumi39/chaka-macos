import ChakaKit
import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var store: AppStore
    @State private var launchAtLoginDraft: Bool = true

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
                        Picker(l10n.text(.language), selection: $store.language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.nativeLabel(in: store.locale))
                                    .tag(lang)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .frame(maxWidth: 160, alignment: .trailing)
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
