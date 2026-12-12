import AppKit
import SwiftUI
import WebKit

/// An in-app window that shows Amazon's Kindle settings page.
///
/// People sign in to Amazon themselves, right on Amazon's own page. The app
/// never sees or keeps their Amazon password. It only looks at the page's text
/// for two things: a Send to Kindle address (something@kindle.com), and
/// whether their Gmail address already shows on the page's approved list.
final class AmazonHelper: NSObject, ObservableObject {
    static let shared = AmazonHelper()

    /// Send to Kindle addresses seen on the current page.
    @Published var addresses: [String] = []
    /// True when the Gmail address shows on the current page (the approved list).
    @Published var gmailSeen = false
    @Published var canGoBack = false
    @Published var isLoading = false

    let webView: WKWebView
    private var window: NSWindow?
    private var gmail = ""

    private static let handlerName = "kindleDrop"

    private override init() {
        let config = WKWebViewConfiguration()
        // Nothing from Amazon is kept on disk; the sign-in lasts until the app quits.
        config.websiteDataStore = .nonPersistent()
        // Present as Safari, which Amazon supports.
        config.applicationNameForUserAgent = "Version/17.0 Safari/605.1.15"
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.configuration.userContentController.add(self, name: AmazonHelper.handlerName)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        installScripts()
    }

    // MARK: Window

    func show(state: AppState) {
        setGmail(state.draftGmail)
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 780),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Amazon: Kindle settings"
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 700, height: 500)
            window.contentView = NSHostingView(rootView: AmazonHelperView(helper: self)
                .environmentObject(state))
            window.center()
            self.window = window
        }
        if webView.url == nil {
            webView.load(URLRequest(url: Links.amazonSettings))
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
    }

    func goBack() { webView.goBack() }
    func reload() { webView.reload() }
    func startOver() { webView.load(URLRequest(url: Links.amazonSettings)) }

    // MARK: Page script

    /// Tells the page script which Gmail address to look for.
    func setGmail(_ address: String) {
        let clean = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean != gmail else { return }
        gmail = clean
        gmailSeen = false
        installScripts()
        webView.evaluateJavaScript(AmazonHelper.gmailScript(clean), completionHandler: nil)
    }

    private func installScripts() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(WKUserScript(source: AmazonHelper.gmailScript(gmail),
                                              injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))
        controller.addUserScript(WKUserScript(source: AmazonHelper.scanScript,
                                              injectionTime: .atDocumentEnd,
                                              forMainFrameOnly: true))
    }

    private static func gmailScript(_ gmail: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [gmail])) ?? Data("[\"\"]".utf8)
        let literal = String(data: data, encoding: .utf8) ?? "[\"\"]"
        return "window.__kindleDropGmail = \(literal)[0];"
    }

    /// Looks over the page every second and a half. On Amazon's Preferences page
    /// it opens the Personal Document Settings section once, so the Kindle
    /// address and the approved list show without extra clicks.
    private static let scanScript = """
    (function () {
      var host = location.hostname;
      if (!(host === 'amazon.com' || /\\.amazon\\.com$/.test(host))) return;
      if (window.__kindleDropScanning) return;
      window.__kindleDropScanning = true;
      var last = null, opened = false;

      function openSection() {
        var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        var node;
        while ((node = walker.nextNode())) {
          if ((node.nodeValue || '').trim() !== 'Personal Document Settings') continue;
          var el = node.parentElement;
          if (!el || el.offsetParent === null) continue;
          var target = el.closest('a,button,[role="button"],[role="tab"],[aria-expanded]') || el;
          opened = true;
          target.click();
          setTimeout(function () { el.scrollIntoView({block: 'start'}); }, 400);
          return;
        }
      }

      function scan() {
        if (!document.body) return;
        var text = document.body.innerText || '';
        var found = text.match(/[A-Za-z0-9._%+-]+@kindle\\.com/gi) || [];
        var list = [];
        for (var i = 0; i < found.length && list.length < 10; i++) {
          var a = found[i].toLowerCase();
          if (list.indexOf(a) < 0) list.push(a);
        }
        if (!list.length && !opened && location.pathname.indexOf('/mycd') >= 0
            && location.hash.indexOf('settings') >= 0) {
          openSection();
        }
        var g = window.__kindleDropGmail || '';
        var seen = g.length > 0 && text.toLowerCase().indexOf(g) >= 0;
        var key = list.join(',') + '|' + seen;
        if (key !== last) {
          last = key;
          window.webkit.messageHandlers.kindleDrop.postMessage({addresses: list, gmailSeen: seen});
        }
      }

      scan();
      setInterval(scan, 1500);
    })();
    """

    static func isAmazon(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "amazon.com" || host.hasSuffix(".amazon.com")
    }

    static func isKindleAddress(_ text: String) -> Bool {
        guard text.count <= 100, text.hasSuffix("@kindle.com") else { return false }
        let name = text.dropLast("@kindle.com".count)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789._%+-")
        return !name.isEmpty && name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private func updateNavigation() {
        canGoBack = webView.canGoBack
        isLoading = webView.isLoading
    }
}

extension AmazonHelper: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        // Only trust messages from Amazon's own top-level page.
        guard message.name == AmazonHelper.handlerName,
              message.frameInfo.isMainFrame,
              let url = webView.url, AmazonHelper.isAmazon(url),
              let body = message.body as? [String: Any] else { return }
        let found = (body["addresses"] as? [String] ?? [])
            .map { $0.lowercased() }
            .filter { AmazonHelper.isKindleAddress($0) }
        addresses = Array(found.prefix(10))
        gmailSeen = (body["gmailSeen"] as? Bool ?? false) && !gmail.isEmpty
    }
}

extension AmazonHelper: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // Frames inside the page load normally; only the page itself stays on Amazon.
        if let frame = action.targetFrame, !frame.isMainFrame {
            decisionHandler(.allow)
            return
        }
        guard let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        if AmazonHelper.isAmazon(url) || url.absoluteString == "about:blank" {
            decisionHandler(.allow)
        } else {
            // Anything off Amazon opens in the person's own browser.
            if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        addresses = []
        gmailSeen = false
        updateNavigation()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateNavigation()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        updateNavigation()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        updateNavigation()
    }
}

extension AmazonHelper: WKUIDelegate {
    /// Links that open a new window load here (Amazon) or in the browser (anything else).
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if AmazonHelper.isAmazon(url) {
                webView.load(URLRequest(url: url))
            } else if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
    }
}

// MARK: Views

struct AmazonWebView: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

struct AmazonHelperView: View {
    @ObservedObject var helper: AmazonHelper
    @EnvironmentObject var state: AppState
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Sign in to Amazon below. Kindle Drop never sees your Amazon password.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                kindleRow
                gmailRow
                HStack(spacing: 10) {
                    Button(action: helper.goBack) { Image(systemName: "chevron.left") }
                        .disabled(!helper.canGoBack)
                        .help("Back")
                    Button(action: helper.reload) { Image(systemName: "arrow.clockwise") }
                        .help("Reload")
                    Button("Go to Kindle settings") { helper.startOver() }
                    if helper.isLoading {
                        ProgressView().scaleEffect(0.5).frame(width: 14, height: 14)
                    }
                    Spacer()
                    Button("Done") { helper.close() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
            Divider()
            AmazonWebView(webView: helper.webView)
        }
        .frame(minWidth: 700, minHeight: 500)
        .onChange(of: state.draftGmail) { helper.setGmail($0) }
    }

    private var kindleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("1.").bold()
            if helper.addresses.isEmpty {
                Text("Your Kindle's address will show here once Amazon's page lists it.")
                    .foregroundColor(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(helper.addresses.count == 1
                         ? "Found your Kindle's address:"
                         : "Found these addresses. Pick the one Amazon lists next to your Kindle:")
                    ForEach(helper.addresses, id: \.self) { address in
                        HStack(spacing: 8) {
                            Text(address).font(.system(.body, design: .monospaced))
                            if state.draftKindle.lowercased() == address {
                                Label("Added to Setup", systemImage: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Button("Use this address") { state.draftKindle = address }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var gmailRow: some View {
        let gmail = state.draftGmail.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("2.").bold()
            if !AppState.looksLikeEmail(gmail) {
                Text("Enter your Gmail address in Setup, then come back here to approve it.")
                    .foregroundColor(.secondary)
            } else if helper.gmailSeen {
                Label("\(gmail) is on Amazon's approved list.", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Approve your Gmail:")
                        Button(copied ? "Copied" : "Copy \(gmail)") { copy(gmail) }
                    }
                    Text("Under Approved Personal Document E-mail List, click Add a new approved e-mail address, paste, and click Add.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
    }
}
