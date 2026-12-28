import AppKit
import ChakaKit

/// Loads and caches the 3-state rounded Chakana menu bar template icons exported by `chaka-core/brand`.
enum TrayIconLoader {
    private static let cache: [TrayState: NSImage] = {
        var result: [TrayState: NSImage] = [:]
        for state in [TrayState.off, .proxy, .proxyTailnet] {
            result[state] = load(state)
        }
        return result
    }()

    static func image(for state: TrayState) -> NSImage {
        cache[state] ?? load(state)
    }

    private static func load(_ state: TrayState) -> NSImage {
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
            img.accessibilityDescription = "Chaka"
            return img
        }
        let fallback = NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: "Chaka")
            ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }
}
