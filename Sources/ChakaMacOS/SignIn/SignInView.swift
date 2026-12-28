import AppKit
import ChakaKit
import SwiftUI

/// Calm, scrollable obsidian Sign-In screen with clear button and required-update banner support.
struct SignInView: View {
    let store: AppStore
    @State private var pass = ""
    @FocusState private var isFieldFocused: Bool

    private var l10n: L10n { store.l10n }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let update = store.visibleUpdateBanner, update.status == .updateRequired {
                    PriorityBannerView(store: store)
                }

                Spacer(minLength: 16)

                VStack(spacing: 10) {
                    ChakanaEmblem(trayState: .off, size: 48)
                    Text("Chaka")
                        .font(ChakaFont.display)
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.signInSubtitle))
                        .font(ChakaFont.meta)
                        .foregroundStyle(ChakaTheme.muted)
                }

                ChakaCard(padding: 16, cornerRadius: ChakaTheme.radiusCard) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(l10n.text(.signInFieldLabel))
                                .font(ChakaFont.captionStrong)
                                .foregroundStyle(ChakaTheme.muted)

                            HStack(spacing: 4) {
                                TextField(
                                    "",
                                    text: $pass,
                                    prompt: Text(l10n.text(.signInPlaceholder)).foregroundStyle(ChakaTheme.faint)
                                )
                                .textFieldStyle(.plain)
                                .font(ChakaFont.meta)
                                .foregroundStyle(ChakaTheme.porcelain)
                                .focused($isFieldFocused)
                                .onSubmit { submit() }

                                if !pass.isEmpty {
                                    Button(l10n.text(.clearInput), systemImage: "xmark.circle.fill") {
                                        pass = ""
                                    }
                                    .labelStyle(.iconOnly)
                                    .font(ChakaFont.captionStrong)
                                    .buttonStyle(ChakaIconButtonStyle(size: 22))
                                    .help(l10n.text(.clearInput))
                                }

                                Button(l10n.text(.paste), systemImage: "doc.on.clipboard") {
                                    if let clip = NSPasteboard.general.string(forType: .string) {
                                        pass = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                                    }
                                }
                                .labelStyle(.iconOnly)
                                .font(ChakaFont.captionStrong)
                                .buttonStyle(ChakaIconButtonStyle(size: 22))
                                .help(l10n.text(.pasteHelp))
                            }
                            .padding(.leading, 10)
                            .padding(.trailing, 5)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .fill(ChakaTheme.canvas)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .strokeBorder(isFieldFocused ? ChakaTheme.cobalt : ChakaTheme.hairlineStrong, lineWidth: 1)
                            )
                        }

                        if let err = store.errorMessage, !err.isEmpty {
                            Text(err)
                                .font(ChakaFont.caption)
                                .foregroundStyle(ChakaTheme.danger)
                                .textSelection(.enabled)
                        }

                        Button(action: submit) {
                            HStack(spacing: 6) {
                                if store.isBusy {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.porcelain)
                                }
                                Text(l10n.text(.continueAction))
                            }
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: false))
                        .disabled(store.isBusy || pass.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Text(l10n.text(.signInInviteHint))
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.faint)

                Spacer(minLength: 16)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { isFieldFocused = true }
    }

    private func submit() {
        let value = pass.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !store.isBusy else { return }
        Task {
            if await store.signIn(accessPass: value) {
                pass = ""
            }
        }
    }
}
