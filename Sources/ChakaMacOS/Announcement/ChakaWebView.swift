import AppKit
import ChakaKit
import SwiftUI
import WebKit

/// Custom WKWebView stripping raw browser context menu clutter for a native macOS feel.
final class NativeH5WebView: WKWebView {
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        let allowed = Set([
            "WKMenuItemIdentifierCopy",
            "WKMenuItemIdentifierSelectAll",
            "WKMenuItemIdentifierCopyLink",
        ])
        for item in menu.items.reversed() {
            if let id = item.identifier?.rawValue, allowed.contains(id) {
                continue
            }
            if item.isSeparatorItem {
                continue
            }
            menu.removeItem(item)
        }
        // Collapse trailing/leading/duplicate separators
        while menu.items.first?.isSeparatorItem == true {
            menu.removeItem(at: 0)
        }
        while menu.items.last?.isSeparatorItem == true {
            menu.removeItem(at: menu.items.count - 1)
        }
    }
}

/// Thin weak wrapper preventing `WKUserContentController` from retaining the coordinator.
private final class WeakScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

/// Obsidian Indigo native-feeling WebKit host for optional backend-pushed H5 notices.
struct ChakaWebView: NSViewRepresentable {
    let url: URL
    let appVersion: String
    let locale: ResolvedLocale
    let reloadTrigger: Int
    @Binding var isLoading: Bool
    @Binding var progress: Double
    @Binding var pageTitle: String
    @Binding var loadError: String?
    let onDeepLink: (URL) -> Void
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NativeH5WebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.applicationNameForUserAgent = "Chaka/\(appVersion)"

        let bridgeJS = """
        (function() {
          try {
            if (!document.querySelector('meta[name="color-scheme"]')) {
              var meta = document.createElement('meta');
              meta.name = 'color-scheme';
              meta.content = 'dark';
              (document.head || document.documentElement).appendChild(meta);
            }
            var root = document.documentElement.style;
            root.setProperty('--chaka-canvas', '#0E1320');
            root.setProperty('--chaka-surface', '#161D2E');
            root.setProperty('--chaka-text', '#F4F7FC');
            root.setProperty('--chaka-muted', '#ABB7CD');
            root.setProperty('--chaka-accent', '#4E77CE');
            window.chaka = Object.freeze({
              version: \(jsonString(appVersion)),
              locale: \(jsonString(locale.rawValue)),
              close: function() {
                window.webkit.messageHandlers.chakaBridge.postMessage({ action: 'close' });
              },
              openExternal: function(url) {
                window.webkit.messageHandlers.chakaBridge.postMessage({ action: 'openExternal', url: String(url || '') });
              }
            });
          } catch (e) {}
        })();
        """
        let script = WKUserScript(source: bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        config.userContentController.addUserScript(script)
        config.userContentController.add(WeakScriptMessageProxy(delegate: context.coordinator), name: "chakaBridge")

        let webView = NativeH5WebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = NSColor(ChakaTheme.canvas)

        context.coordinator.attachObservers(to: webView)
        context.coordinator.loadInitial(url: url, in: webView, locale: locale)
        return webView
    }

    func updateNSView(_ webView: NativeH5WebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            loadError = nil
            var req = URLRequest(url: url)
            req.setValue(locale.rawValue, forHTTPHeaderField: "Accept-Language")
            webView.load(req)
        } else if context.coordinator.loadedURL != url {
            context.coordinator.loadInitial(url: url, in: webView, locale: locale)
        }
    }

    static func dismantleNSView(_ webView: NativeH5WebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "chakaBridge")
        coordinator.detachObservers()
    }

    private func jsonString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let s = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return s
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: ChakaWebView
        var loadedURL: URL?
        var lastReloadTrigger: Int

        private var progressObs: NSKeyValueObservation?
        private var loadingObs: NSKeyValueObservation?
        private var titleObs: NSKeyValueObservation?

        init(parent: ChakaWebView) {
            self.parent = parent
            self.lastReloadTrigger = parent.reloadTrigger
        }

        func attachObservers(to webView: WKWebView) {
            progressObs = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    self?.parent.progress = wv.estimatedProgress
                }
            }
            loadingObs = webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    self?.parent.isLoading = wv.isLoading
                }
            }
            titleObs = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    if let t = wv.title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                        self?.parent.pageTitle = t
                    }
                }
            }
        }

        func detachObservers() {
            progressObs?.invalidate()
            loadingObs?.invalidate()
            titleObs?.invalidate()
            progressObs = nil
            loadingObs = nil
            titleObs = nil
        }

        func loadInitial(url: URL, in webView: WKWebView, locale: ResolvedLocale) {
            loadedURL = url
            parent.loadError = nil
            var req = URLRequest(url: url)
            req.setValue(locale.rawValue, forHTTPHeaderField: "Accept-Language")
            webView.load(req)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "chakaBridge",
                  let body = message.body as? [String: Any],
                  let action = body["action"] as? String else {
                return
            }
            let rawURL = body["url"] as? String
            switch action {
            case "close":
                parent.onClose()
            case "openExternal":
                if let rawURL,
                   let ext = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
                   ext.scheme?.lowercased() == "https" {
                    NSWorkspace.shared.open(ext)
                }
            default:
                break
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            guard let target = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = target.scheme?.lowercased() ?? ""
            if scheme == "chaka" || scheme == "asumi" {
                parent.onDeepLink(target)
                decisionHandler(.cancel)
                return
            }
            if scheme == "about" {
                decisionHandler(.allow)
                return
            }
            if scheme != "https" {
                decisionHandler(.cancel)
                return
            }
            let currentHost = loadedURL?.host?.lowercased()
            if navigationAction.navigationType == .linkActivated {
                if navigationAction.targetFrame == nil || target.host?.lowercased() != currentHost {
                    NSWorkspace.shared.open(target)
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let target = navigationAction.request.url, target.scheme?.lowercased() == "https" {
                NSWorkspace.shared.open(target)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            parent.loadError = error.localizedDescription
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            parent.loadError = error.localizedDescription
        }
    }
}
