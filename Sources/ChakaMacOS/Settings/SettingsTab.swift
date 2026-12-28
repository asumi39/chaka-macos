import ChakaKit
import SwiftUI

extension SettingsTabID {
    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .network: return "network"
        case .updates: return "arrow.down.circle"
        case .account: return "person.crop.circle"
        }
    }

    func title(using l10n: L10n) -> String {
        switch self {
        case .general: return l10n.text(.settingsTabGeneral)
        case .network: return l10n.text(.settingsTabNetwork)
        case .updates: return l10n.text(.settingsTabUpdates)
        case .account: return l10n.text(.settingsTabAccount)
        }
    }
}
