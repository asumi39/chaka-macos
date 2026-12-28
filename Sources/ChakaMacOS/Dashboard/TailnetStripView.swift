import AppKit
import ChakaKit
import SwiftUI

/// De-boxed flat Tailnet switcher strip sitting directly on `ChakaTheme.canvas`.
/// Uses dedicated `ChakaChipButtonStyle` (fixes double-padding/double-hover bug).
struct TailnetStripView: View {
    let store: AppStore
    let isPopover: Bool
    let onOpenAddTailnet: () -> Void
    let onManageTailnets: () -> Void

    private var l10n: L10n { store.l10n }

    var body: some View {
        let profiles = store.state?.tailnets ?? []

        HStack(spacing: 8) {
            Text(l10n.text(.tailnet))
                .font(ChakaFont.metaMedium)
                .foregroundStyle(ChakaTheme.muted)

            if profiles.isEmpty {
                Text(l10n.text(.tailnetNoneConnected))
                    .font(ChakaFont.meta)
                    .foregroundStyle(ChakaTheme.faint)

                Spacer()

                Button {
                    onOpenAddTailnet()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(ChakaFont.captionStrong)
                        Text(l10n.text(.add))
                            .font(ChakaFont.metaMedium)
                    }
                }
                .buttonStyle(ChakaTextButtonStyle())
                .help(l10n.text(.addTailnetProfileHelp))
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        Button(l10n.text(.off)) {
                            Task { await store.switchTailnet(id: nil) }
                        }
                        .buttonStyle(
                            ChakaChipButtonStyle(
                                active: store.state?.activeTailnetId == nil,
                                isOff: true
                            )
                        )
                        .disabled(store.isBusy)

                        ForEach(profiles) { ts in
                            let isPending = ts.status == "starting" || ts.status == "needs_auth"
                            Button {
                                handleChipTap(ts)
                            } label: {
                                HStack(spacing: 5) {
                                    if ts.active || isPending {
                                        Circle()
                                            .fill(isPending ? ChakaTheme.warning : ChakaTheme.glacier)
                                            .frame(width: 5, height: 5)
                                    } else if ts.driver == .system {
                                        Image(systemName: "desktopcomputer")
                                            .font(ChakaFont.caption)
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Text(ts.name)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(
                                ChakaChipButtonStyle(
                                    active: ts.active || isPending,
                                    accentFill: isPending ? ChakaTheme.warning.opacity(0.14) : ChakaTheme.glacierSoft
                                )
                            )
                            .disabled(store.isBusy)
                            .help(ts.status == "needs_auth" ? l10n.text(.tailnetNeedsAuthHelp) : ts.name)
                            .contextMenu {
                                if ts.status == "needs_auth", let auth = ts.authUrl, let url = URL(string: auth) {
                                    Button(l10n.text(.authorizeInBrowser)) {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                if let ip = ts.ips?.first, !ip.isEmpty {
                                    Button(l10n.format(.copyIPFormat, ip)) {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(ip, forType: .string)
                                    }
                                }
                                if isPending {
                                    Button(l10n.text(.cancelSignIn), role: .destructive) {
                                        Task { await store.cancelTailnetLogin(id: ts.id) }
                                    }
                                } else if ts.driver == .embedded {
                                    Button(l10n.text(.removeEllipsis), role: .destructive) {
                                        onManageTailnets()
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)

                HStack(spacing: 2) {
                    Button(l10n.text(.addTailnetTitle), systemImage: "plus", action: onOpenAddTailnet)
                        .labelStyle(.iconOnly)
                        .font(ChakaFont.captionStrong)
                        .buttonStyle(ChakaIconButtonStyle(size: 24))
                        .help(l10n.text(.addTailnetProfileHelp))

                    Button(l10n.text(.manageTailnets), systemImage: "slider.horizontal.3", action: onManageTailnets)
                        .labelStyle(.iconOnly)
                        .font(ChakaFont.captionStrong)
                        .buttonStyle(ChakaIconButtonStyle(size: 24))
                        .help(l10n.text(.manageTailnets))
                }
            }
        }
        .frame(height: isPopover ? 26 : 28)
    }

    private func handleChipTap(_ ts: TailnetProfile) {
        if ts.status == "needs_auth", let auth = ts.authUrl, let url = URL(string: auth) {
            NSWorkspace.shared.open(url)
        } else if ts.status == "starting" {
            return
        } else {
            Task { await store.switchTailnet(id: ts.id) }
        }
    }
}
