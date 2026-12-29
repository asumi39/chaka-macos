import AppKit
import ChakaKit

/// Loads and caches the 3-state rounded Chakana menu bar template icons exported by `chaka-core/brand`.
@MainActor
enum TrayIconLoader {
    private static let allStates: [TrayState] = [.off, .proxy, .proxyTailnet]

    private static let cache: [TrayState: NSImage] = {
        var result: [TrayState: NSImage] = [:]
        for state in allStates {
            result[state] = load(state)
        }
        return result
    }()

    static func image(for state: TrayState) -> NSImage {
        cache[state] ?? load(state)
    }

    /// Exercises icon loading across every state and returns true only when all real PNG assets resolve.
    static func verifyBundledIcons() -> Bool {
        for state in allStates {
            _ = image(for: state)
        }
        return allStates.allSatisfy { loadBundledImage(for: $0) != nil }
    }

    private static func resourceSpec(for state: TrayState) -> (name: String, fallbackSymbol: String) {
        switch state {
        case .off:
            return ("tray-off", "square")
        case .proxy:
            return ("tray-proxy", "square.fill")
        case .proxyTailnet:
            return ("tray-proxy_tailnet", "square.inset.filled")
        }
    }

    private static func searchBundles() -> [Bundle] {
        // Packaged .app builds resolve icons from Bundle.main (Contents/Resources)
        // or the nested resource bundle via Bundle(url:): SwiftPM's generated
        // Bundle.module accessor varies across toolchains and may crash immediately
        // if it never consults Contents/Resources.
        if Bundle.main.bundleURL.pathExtension.lowercased() == "app" {
            var bundles: [Bundle] = [.main]
            if let nestedURL = Bundle.main.resourceURL?.appendingPathComponent("ChakaMacOS_ChakaMacOS.bundle"),
               let nested = Bundle(url: nestedURL) {
                bundles.append(nested)
            }
            return bundles
        }
        // Outside an .app (swift run / tests), fall back to SwiftPM's Bundle.module.
        return [.main, .module]
    }

    private static func loadBundledImage(for state: TrayState) -> NSImage? {
        let name = "\(resourceSpec(for: state).name)@2x"
        for bundle in searchBundles() {
            if let img = image(named: name, in: bundle) {
                return img
            }
        }
        return nil
    }

    private static func load(_ state: TrayState) -> NSImage {
        if let img = loadBundledImage(for: state) {
            return img
        }
        let fallbackSymbol = resourceSpec(for: state).fallbackSymbol
        let fallback = NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: "Chaka")
            ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }

    private static func image(named name: String, in bundle: Bundle) -> NSImage? {
        guard let url = bundle.url(forResource: name, withExtension: "png"),
              let img = NSImage(contentsOf: url) else { return nil }
        img.isTemplate = true
        img.size = NSSize(width: 18, height: 18)
        img.accessibilityDescription = "Chaka"
        return img
    }
}
