import AppKit
import SwiftUI

/// Flat Obsidian Indigo window ground (no gradients, no halos).
struct ChakaBackdrop: View {
    var body: some View {
        ChakaTheme.canvas.ignoresSafeArea()
    }
}

/// Crisp 1px horizontal hairline divider aligned to the surface grid.
struct ChakaDivider: View {
    var body: some View {
        Rectangle()
            .fill(ChakaTheme.hairline)
            .frame(height: 1)
    }
}

/// Quiet elevated container reserved strictly for the Hero Connection Deck
/// and Settings/Tailnet form groups. Flat fill + 1px border, zero scanline lip.
struct ChakaCard<Content: View>: View {
    var padding: CGFloat = 12
    var cornerRadius: CGFloat = ChakaTheme.radiusCard
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
            )
    }
}

/// Allows dragging a `.hiddenTitleBar` macOS window from its custom top bar.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}
