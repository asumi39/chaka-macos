import AppKit
import ChakaKit
import SwiftUI

/// Dedicated native `cdn.asumi.xyz` sign-in view.
/// Zero server URL fields, zero decorative glows, crisp Obsidian Indigo restraint.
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
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.signInSubtitle))
                        .font(.system(size: 12))
                        .foregroundStyle(ChakaTheme.muted)
                }
            }

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    TextField(l10n.text(.signInPlaceholder), text: $pass)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(ChakaTheme.porcelain)
                        .focused($fieldFocused)
                        .onSubmit(submit)

                    Button(l10n.text(.paste)) {
                        if let clip = NSPasteboard.general.string(forType: .string) {
                            pass = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .font(.system(size: 12, weight: .medium))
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

                Button(action: submit) {
                    HStack(spacing: 6) {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        }
                        Text(l10n.text(.continueAction))
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                .buttonStyle(ChakaPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!canSubmit)

                if let err = store.visibleError {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundStyle(ChakaTheme.danger)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
            }

            Text(l10n.text(.signInInviteHint))
                .font(.system(size: 11))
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
