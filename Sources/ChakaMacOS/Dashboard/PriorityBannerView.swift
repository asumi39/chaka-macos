import AppKit
import ChakaKit
import SwiftUI

/// Renders at most ONE inline banner in strict priority order:
/// Required App Update > Helper Service Upgrade/Migration > Error > Optional App Update.
struct PriorityBannerView: View {
    let store: AppStore
    private var l10n: L10n { store.l10n }

    var body: some View {
        if let update = store.visibleUpdateBanner, update.status == .updateRequired {
            ChakaInlineBanner(
                systemImage: "exclamationmark.triangle.fill",
                accent: ChakaTheme.danger,
                message: requiredUpdateMessage(update),
                detail: l10n.text(.updateRequiredBody),
                actionTitle: updateActionTitle(update),
                actionIsPrimary: true,
                onAction: { store.installOrApplyAppUpdate() }
            )
        } else if store.helperApprovalRequired {
            ChakaInlineBanner(
                systemImage: "lock.shield.fill",
                accent: ChakaTheme.warning,
                message: l10n.text(.helperApprovalRequiredBanner),
                actionTitle: l10n.text(.openLoginItemsSettings),
                actionIsPrimary: true,
                onAction: { store.openLoginItemsSettings() }
            )
        } else if store.helperNeedsUpgrade, let helper = store.helperInfo {
            ChakaInlineBanner(
                systemImage: "wrench.and.screwdriver.fill",
                accent: ChakaTheme.warning,
                message: helperMessage(helper),
                actionTitle: store.isUpgradingHelper ? nil : l10n.text(.updateService),
                actionIsPrimary: true,
                onAction: {
                    Task { await store.upgradeTUNService() }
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
                message: optionalUpdateMessage(update),
                actionTitle: updateActionTitle(update),
                actionIsPrimary: true,
                onAction: { store.installOrApplyAppUpdate() },
                dismissLabel: l10n.text(.dismiss),
                onDismiss: { store.dismissOptionalUpdate() }
            )
        }
    }

    private func helperMessage(_ helper: HelperInfo) -> String {
        switch helper.status {
        case .legacy:
            return l10n.text(.helperLegacyBanner)
        case .incompatible:
            return l10n.text(.helperIncompatibleBanner)
        default:
            return l10n.text(.helperOutdatedBanner)
        }
    }

    private func requiredUpdateMessage(_ update: UpdateInfo) -> String {
        switch store.appUpdatePhase {
        case .downloading(let frac):
            return l10n.format(.downloadingUpdate, "\(Int((frac * 100).rounded()))%")
        case .verifying:
            return l10n.text(.verifyingUpdate)
        case .installing:
            return l10n.text(.installingUpdate)
        case .readyToRestart(let ver, _):
            return l10n.format(.updateReadyToRestart, "v\(ver)")
        default:
            return l10n.format(.updateRequiredTitle, update.displayMinVersion.isEmpty ? update.displayLatestVersion : update.displayMinVersion)
        }
    }

    private func optionalUpdateMessage(_ update: UpdateInfo) -> String {
        switch store.appUpdatePhase {
        case .downloading(let frac):
            return l10n.format(.downloadingUpdate, "\(Int((frac * 100).rounded()))%")
        case .verifying:
            return l10n.text(.verifyingUpdate)
        case .installing:
            return l10n.text(.installingUpdate)
        case .readyToRestart(let ver, _):
            return l10n.format(.updateReadyToRestart, "v\(ver)")
        default:
            return l10n.format(.updateAvailableTitle, update.displayLatestVersion)
        }
    }

    private func updateActionTitle(_ update: UpdateInfo) -> String? {
        switch store.appUpdatePhase {
        case .readyToRestart:
            return l10n.text(.restartToUpdate)
        case .downloading, .verifying, .installing:
            return nil
        default:
            if store.canSelfUpdateCurrentOffer {
                return l10n.text(.updateNow)
            }
            return update.actionURL != nil ? l10n.text(.downloadUpdate) : nil
        }
    }
}
