import AppKit
import ChakaKit

/// Loads the 3-state rounded Chakana menu bar template icons exported by `chaka-core/brand`.
enum TrayIconLoader {
    static func image(for state: TrayState) -> NSImage {
        let resourceName: String
        let fallbackSymbol: String
        switch state {
        case .off:
            resourceName = "tray-off"
            fallbackSymbol = "square"
        case .proxy:
            resourceName = "tray-proxy"
            fallbackSymbol = "square.fill"
        case .proxyTailnet:
            resourceName = "tray-proxy_tailnet"
            fallbackSymbol = "square.inset.filled"
        }

        if let url = Bundle.module.url(forResource: "\(resourceName)@2x", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            img.isTemplate = true
            img.size = NSSize(width: 18, height: 18)
            return img
        }
        let fallback = NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: "Chaka")
            ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }
}
