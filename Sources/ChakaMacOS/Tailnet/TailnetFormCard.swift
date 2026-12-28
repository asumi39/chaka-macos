import ChakaKit
import SwiftUI

struct TailnetFormCard: View {
    let l10n: L10n
    @Binding var name: String
    @Binding var hostname: String
    @Binding var authKey: String
    @Binding var exitNode: String
    @Binding var acceptRoutes: Bool
    @Binding var showAdvanced: Bool

    var body: some View {
        ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
            VStack(alignment: .leading, spacing: 12) {
                InsetTextField(
                    label: l10n.text(.fieldName),
                    placeholder: l10n.text(.fieldNameOptionalPlaceholder),
                    text: $name
                )

                ChakaDivider()

                SettingsToggleRow(
                    title: l10n.text(.acceptSubnetRoutes),
                    isOn: $acceptRoutes
                )

                ChakaDivider()

                DisclosureGroup(isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        InsetTextField(
                            label: l10n.text(.fieldHostname),
                            placeholder: l10n.text(.fieldHostnamePlaceholder),
                            text: $hostname
                        )
                        InsetTextField(
                            label: l10n.text(.fieldExitNode),
                            placeholder: l10n.text(.fieldExitNodePlaceholder),
                            text: $exitNode
                        )
                        InsetSecureField(
                            label: l10n.text(.fieldAuthKey),
                            placeholder: l10n.text(.fieldAuthKeyPlaceholder),
                            text: $authKey
                        )
                    }
                    .padding(.top, 10)
                } label: {
                    Text(l10n.text(.advancedOptions))
                        .font(ChakaFont.metaStrong)
                        .foregroundStyle(ChakaTheme.muted)
                }
                .tint(ChakaTheme.faint)
            }
        }
    }
}
