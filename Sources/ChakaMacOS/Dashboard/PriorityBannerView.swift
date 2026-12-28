import AppKit
import ChakaKit
import SwiftUI

/// Renders at most ONE inline banner in strict priority order:
/// Required Update (non-dismissible) > Error (contextual Retry) > Optional Update.
struct PriorityBannerView: View {
    let store: AppStore
    private var l10n: L10n { store.l10n }

    var body: some View {
        if let update = store.visibleUpdateBanner, update.status == .updateRequired {
            ChakaInlineBanner(
                systemImage: "exclamationmark.triangle.fill",
                accent: ChakaTheme.danger,
                message: l10n.format(.updateRequiredTitle, update.displayMinVersion.isEmpty ? update.displayLatestVersion : update.displayMinVersion),
                detail: l10n.text(.updateRequiredBody),
                actionTitle: update.actionURL != nil ? l10n.text(.downloadUpdate) : nil,
                actionIsPrimary: true,
                onAction: {
                    if let url = update.actionURL {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        } else if let err = store.visibleError {
            ChakaInlineBanner(
                systemImage: "exclamationmark.circle.fill",
                accent: ChakaTheme.danger,
                message: err,
                actionTitle: store.retryAction != nil ? l10n.text(.retry) : nil,
                onAction: {
                    Task { await store.retryLastAction() }
                },
                dismissLabel: store.errorMessage != nil ? l10n.text(.dismissError) : nil,
                onDismiss: { store.dismissError() }
            )
        } else if let update = store.visibleUpdateBanner, update.status == .updateAvailable {
            ChakaInlineBanner(
                systemImage: "arrow.down.circle.fill",
                accent: ChakaTheme.cobaltBright,
                message: l10n.format(.updateAvailableTitle, update.displayLatestVersion),
                actionTitle: update.actionURL != nil ? l10n.text(.downloadUpdate) : nil,
                actionIsPrimary: true,
                onAction: {
                    if let url = update.actionURL {
                        NSWorkspace.shared.open(url)
                    }
                },
                dismissLabel: l10n.text(.dismiss),
                onDismiss: { store.dismissOptionalUpdate() }
            )
        }
    }
}
