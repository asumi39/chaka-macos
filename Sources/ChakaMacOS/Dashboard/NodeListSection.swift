import ChakaKit
import SwiftUI

/// De-boxed flat Raycast/Apple-style grouped Lines list rendered directly on `ChakaTheme.canvas`.
struct NodeListSection: View {
    let store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { store.l10n }

    var body: some View {
        let groups = store.state?.groups ?? []
        let selectedNode = store.state?.selectedNode ?? ""

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l10n.text(.lines))
                    .font(ChakaFont.metaMedium)
                    .foregroundStyle(ChakaTheme.muted)

                Spacer()

                Button {
                    Task { await store.testDelays() }
                } label: {
                    HStack(spacing: 4) {
                        if store.isTestingDelays {
                            ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                        } else {
                            Image(systemName: "waveform.path.ecg")
                                .font(ChakaFont.captionStrong)
                        }
                        Text(l10n.text(.ping))
                            .font(ChakaFont.captionStrong)
                    }
                }
                .buttonStyle(ChakaTextButtonStyle())
                .disabled(!store.isConnected || store.isTestingDelays)
                .help(l10n.text(.pingHelp))
            }
            .padding(.horizontal, ChakaTheme.pageMargin)

            if groups.isEmpty {
                ContentUnavailableView(
                    l10n.text(.noLinesAvailable),
                    systemImage: "network.slash",
                    description: Text(l10n.text(.refreshToSyncLines))
                )
                .padding(.vertical, 20)
                .padding(.horizontal, ChakaTheme.pageMargin)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(groups, id: \.id) { group in
                        let localizedGroup = l10n.groupLabel(id: group.id, fallback: group.label)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(localizedGroup)
                                .font(ChakaFont.captionStrong)
                                .foregroundStyle(ChakaTheme.faint)
                                .padding(.horizontal, ChakaTheme.pageMargin)

                            VStack(spacing: 1) {
                                ForEach(group.nodes) { node in
                                    let delay = store.delays[node.name] ?? node.delayMs
                                    let displayDelay = (delay ?? 0) != 0 ? delay : nil
                                    let localizedTag = l10n.compactTag(node.compactTag)
                                    let showTag = localizedTag != nil
                                        && !group.label.localizedCaseInsensitiveContains(node.compactTag ?? "")
                                        && !localizedGroup.localizedCaseInsensitiveContains(localizedTag ?? "")

                                    NodeRowView(
                                        l10n: l10n,
                                        node: node,
                                        tagLabel: showTag ? localizedTag : nil,
                                        delayMs: displayDelay,
                                        isSelected: selectedNode == node.name,
                                        isBusy: store.isBusy
                                    ) {
                                        Task { await store.selectNode(node.name) }
                                    }
                                }
                            }
                            .padding(.horizontal, ChakaTheme.pageMargin - ChakaTheme.rowBleed)
                        }
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selectedNode)
            }
        }
    }
}
