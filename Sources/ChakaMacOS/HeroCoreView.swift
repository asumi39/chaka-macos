import ChakaKit
import SwiftUI

/// Centered interactive Chakana medallion power control + live connection summary.
struct HeroCoreView: View {
    let trayState: TrayState
    let title: String
    let subtitle: String
    let isBusy: Bool
    let action: () -> Void

    @State private var isHovering = false

    private var ringColor: Color {
        switch trayState {
        case .off: return ChakaTheme.hairlineStrong
        case .proxy: return ChakaTheme.cobalt.opacity(0.65)
        case .proxyTailnet: return ChakaTheme.glacier.opacity(0.65)
        }
    }

    private var haloColor: Color {
        switch trayState {
        case .off: return .clear
        case .proxy: return ChakaTheme.cobalt.opacity(0.35)
        case .proxyTailnet: return ChakaTheme.glacier.opacity(0.32)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Button(action: action) {
                ZStack {
                    // Ambient state aura
                    Circle()
                        .fill(haloColor)
                        .frame(width: 112, height: 112)
                        .blur(radius: 18)

                    // Outer tactile well
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: trayState == .off
                                    ? [Color.white.opacity(0.06), Color.white.opacity(0.02)]
                                    : [Color.white.opacity(0.11), Color.white.opacity(0.03)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 88, height: 88)
                        .overlay(
                            Circle()
                                .strokeBorder(ringColor, lineWidth: trayState == .off ? 1 : 1.5)
                        )
                        .scaleEffect(isHovering ? 1.035 : 1.0)

                    if isBusy {
                        ProgressView()
                            .controlSize(.regular)
                            .tint(ChakaTheme.porcelain)
                    } else {
                        ChakanaEmblem(trayState: trayState, size: 46)
                    }
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.16)) {
                    isHovering = hovering
                }
            }

            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(ChakaTheme.muted)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}
