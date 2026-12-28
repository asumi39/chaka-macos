import AppKit
import ChakaKit
import SwiftUI

/// Dedicated native Chaka sign-in view.
/// Label-above-input form hygiene, zero hardcoded domains, crisp Obsidian Indigo restraint.
struct SignInView: View {
    let store: AppStore
    @State private var pass = ""
    @FocusState private var fieldFocused: Bool

    private var l10n: L10n { store.l10n }

    private var canSubmit: Bool {
        !pass.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.isBusy
    }

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 8)

            VStack(spacing: 12) {
                ChakanaEmblem(trayState: .proxy, size: 50)

                VStack(spacing: 4) {
                    Text("Chaka")
                        .font(ChakaFont.display)
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.signInSubtitle))
                        .font(ChakaFont.meta)
                        .foregroundStyle(ChakaTheme.muted)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l10n.text(.signInFieldLabel))
                        .font(ChakaFont.metaStrong)
                        .foregroundStyle(ChakaTheme.muted)

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $pass,
                            prompt: Text(l10n.text(.signInPlaceholder)).foregroundStyle(ChakaTheme.faint)
                        )
                        .textFieldStyle(.plain)
                        .font(ChakaFont.body)
                        .foregroundStyle(ChakaTheme.porcelain)
                        .focused($fieldFocused)
                        .onSubmit(submit)

                        Button(l10n.text(.paste)) {
                            if let clip = NSPasteboard.general.string(forType: .string) {
                                pass = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                        .buttonStyle(ChakaTextButtonStyle())
                        .font(ChakaFont.metaStrong)
                        .help(l10n.text(.pasteHelp))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                            .fill(ChakaTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                            .strokeBorder(fieldFocused ? ChakaTheme.cobalt : ChakaTheme.hairlineStrong, lineWidth: fieldFocused ? 1.5 : 1)
                    )
                }

                Button(action: submit) {
                    HStack(spacing: 6) {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(ChakaTheme.porcelain)
                        }
                        Text(l10n.text(.continueAction))
                    }
                }
                .buttonStyle(ChakaPrimaryButtonStyle(compact: false))
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)

                if let err = store.visibleError {
                    Text(err)
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.danger)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .textSelection(.enabled)
                }
            }

            Text(l10n.text(.signInInviteHint))
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.faint)
                .multilineTextAlignment(.center)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 26)
        .onAppear {
            fieldFocused = true
        }
    }

    private func submit() {
        guard canSubmit else { return }
        Task {
            _ = await store.signIn(accessPass: pass)
        }
    }
}
