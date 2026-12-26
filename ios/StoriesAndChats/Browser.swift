import Combine
import UIKit
import WebKit

/// A full-screen browser that only opens Instagram. filter.js decides what it shows.
/// That file is shared with the Android app: app/src/main/assets/filter.js
@MainActor
final class Browser: NSObject, ObservableObject {

    // To open on your messages instead, use "https://www.instagram.com/direct/inbox/".
    private static let startPage = URL(string: "https://www.instagram.com/")!

    @Published var isOffline = false
    @Published private(set) var isReady = false // the loading screen stays up until this is true
    private var failedPage = Browser.startPage

    lazy var web: WKWebView = {
        Browser.keepLoginOutOfBackups()

        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true // story videos play in place...
        configuration.mediaTypesRequiringUserActionForPlayback = [] // ...and start by themselves
        configuration.userContentController.addUserScript(
            WKUserScript(source: Browser.loadFilter(), injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )

        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true // swipe from the left edge to go back
        web.isOpaque = false // no white flash in dark mode
        web.backgroundColor = .systemBackground
        #if DEBUG && targetEnvironment(simulator)
        web.isInspectable = true // lets Safari on your Mac look inside the page
        Task { await self.keepLayoutLog() }
        #endif
        web.load(URLRequest(url: Browser.startPage))
        Task { await self.waitForInstagram() }
        return web
    }()

    /// Ready once Instagram shows a page or its login form, or after 15 seconds online.
    private func waitForInstagram() async {
        var checksLeft = 75
        while !isReady {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if isOffline { continue }
            checksLeft -= 1
            let script = "document.querySelector('main, form') !== null"
            let hasLoaded = try? await web.evaluateJavaScript(script) as? Bool
            if hasLoaded == true || checksLeft == 0 { isReady = true }
        }
    }

    func retry() {
        web.load(URLRequest(url: failedPage))
    }

    /// Asks iOS to leave your login out of iCloud and computer backups.
    private static func keepLoginOutOfBackups() {
        for name in ["Cookies", "WebKit"] {
            var folder = URL.libraryDirectory.appending(path: name, directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
        }
    }

    private static func loadFilter() -> String {
        guard let file = Bundle.main.url(forResource: "filter", withExtension: "js"),
              let text = try? String(contentsOf: file, encoding: .utf8)
        else { fatalError("filter.js is missing from the app") }
        return text
    }

    /// Instagram stays in the app, and so do the Meta pages its login can pass through.
    /// Links in chats go through l.instagram.com, so they open in Safari.
    private static func staysInside(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host() else { return false }
        if host.hasPrefix("l.") || host.hasPrefix("lm.") { return false }
        return ["instagram.com", "facebook.com", "meta.com"].contains { site in
            host == site || host.hasSuffix("." + site)
        }
    }
}

extension Browser: WKNavigationDelegate, WKUIDelegate {

    func webView(
        _ webView: WKWebView,
        decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        let isEmbedded = action.targetFrame?.isMainFrame == false
        guard let url = action.request.url, !isEmbedded, !Self.staysInside(url) else {
            decisionHandler(.allow)
            return
        }
        if url.scheme == "https" || url.scheme == "http" { // skips "open in the app" links
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    /// Links that ask for a new window open in this one.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        webView.load(action.request)
        return nil
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        let error = error as NSError
        // Anything else only means the page was redirected or a link was sent to Safari.
        guard error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled else { return }
        failedPage = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? Self.startPage
        isOffline = true
    }

    /// iOS clears the page when memory runs low. Load it again instead of showing a blank screen.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}
