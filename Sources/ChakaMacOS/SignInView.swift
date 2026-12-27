import AppKit
import ChakaKit
import SwiftUI

/// Dedicated native `cdn.asumi.xyz` sign-in view.
/// Zero server URL fields, zero generic subscription/YAML terminology.
struct SignInView: View {
    @Bindable var store: AppStore
    @State private var pass = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 8)

            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(ChakaTheme.cobalt.opacity(0.22))
                        .frame(width: 96, height: 96)
                        .blur(radius: 18)
                    ChakanaEmblem(trayState: .proxy, size: 58)
                }

                VStack(spacing: 5) {
                    Text("Chaka")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text("Sign in with your personal access pass")
                        .font(.system(size: 13))
                        .foregroundStyle(ChakaTheme.muted)
                }
            }

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    TextField("Access pass or personal link", text: $pass)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(ChakaTheme.porcelain)
                        .focused($fieldFocused)
                        .onSubmit(submit)

                    Button("Paste") {
                        if let clip = NSPasteboard.general.string(forType: .string) {
                            pass = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ChakaTheme.glacier)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(ChakaTheme.glacier.opacity(0.14)))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(fieldFocused ? ChakaTheme.cobalt.opacity(0.75) : ChakaTheme.hairline, lineWidth: 1)
                )

                Button(action: submit) {
                    HStack(spacing: 6) {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        }
                        Text("Continue")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [ChakaTheme.cobalt, Color(red: 0.22, green: 0.36, blue: 0.68)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(pass.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)

                if let err = store.errorMessage, !err.isEmpty {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundStyle(ChakaTheme.danger)
                        .multilineTextAlignment(.center)
                }
            }

            HStack(spacing: 5) {
                Circle()
                    .fill(ChakaTheme.positive.opacity(0.85))
                    .frame(width: 5, height: 5)
                Text("cdn.asumi.xyz · Tap “Sign in to Chaka” on your invite page")
                    .font(.system(size: 11))
                    .foregroundStyle(ChakaTheme.faint)
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 26)
        .onAppear {
            fieldFocused = true
        }
    }

    private func submit() {
        Task {
            _ = await store.signIn(accessPass: pass)
        }
    }
}
