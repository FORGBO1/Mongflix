import UIKit
import WebKit

final class MongflixViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    private let assets = Bundle.main.bundleURL.appendingPathComponent("WebAssets", isDirectory: true)
    private var page: URL { assets.appendingPathComponent("index.html") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 13/255, green: 11/255, blue: 20/255, alpha: 1)
        guard FileManager.default.fileExists(atPath: page.path) else {
            let label = UILabel(frame: view.bounds)
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            label.textAlignment = .center
            label.text = "Mongflix is missing its web assets."
            view.addSubview(label)
            return
        }

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.addUserScript(WKUserScript(
            source: Self.inlinePlayback, injectionTime: .atDocumentStart, forMainFrameOnly: false
        ))

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = view.backgroundColor
        webView.scrollView.backgroundColor = view.backgroundColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        view.addSubview(webView)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: safe.topAnchor),
            webView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: safe.bottomAnchor)
        ])

        // Install filters before the first document can create a player.
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "MongflixPlayer", encodedContentRuleList: Self.contentRules
        ) { [weak self, weak webView] rules, error in
            guard let self = self, let webView = webView else { return }
            if let rules = rules {
                webView.configuration.userContentController.add(rules)
            } else if let error = error {
                NSLog("Mongflix content filter unavailable: %@", error.localizedDescription)
            }
            // Navigation restrictions and the frame sandbox also work without the filter.
            webView.loadFileURL(self.page, allowingReadAccessTo: self.assets)
        }
    }

    // Deny new windows even when a tap would normally allow a popup.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let target = action.targetFrame, let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        if target.isMainFrame {
            let isApp = url.isFileURL && url.standardizedFileURL.path == page.path
            decisionHandler(isApp ? .allow : .cancel)
            return
        }

        // Restrict frame documents, not CDN requests for streams, subtitles or artwork.
        let host = url.host?.lowercased() ?? ""
        let isPlayer = url.scheme == "https" && (host == "vidfast.pro" || host.hasSuffix(".vidfast.pro"))
        let isEmpty = url.absoluteString == "about:blank" || url.absoluteString == "about:srcdoc"
        let isLink = action.navigationType == .linkActivated || action.navigationType == .formSubmitted
            || action.navigationType == .formResubmitted
        decisionHandler(!isLink && (isPlayer || isEmpty) ? .allow : .cancel)
    }

    // Player scripts create video elements after the initial frame has loaded.
    private static let inlinePlayback = #"""
    (() => {
      if (window === window.top) return;
      function keepInline(video) {
        if (!video.playsInline) video.playsInline = true;
      }
      document.addEventListener('loadstart', event => {
        if (event.target instanceof HTMLVideoElement) keepInline(event.target);
      }, true);
      new MutationObserver(records => {
        for (const record of records) {
          for (const node of record.addedNodes) {
            if (node.nodeType !== Node.ELEMENT_NODE) continue;
            if (node.matches('video')) keepInline(node);
            node.querySelectorAll('video').forEach(keepInline);
          }
        }
      }).observe(document, {childList: true, subtree: true});
    })();
    """#

    // WebKit content blockers apply inside cross-origin frames, without eating video taps.
    private static let contentRules = #"""
    [
      {"trigger":{"url-filter":".*","resource-type":["popup"]},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?doubleclick\\.net[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?googlesyndication\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?googleadservices\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?popads\\.net[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?popcash\\.net[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?adsterra\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?propellerads\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?onclicka\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?onclickperformance\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?highperformanceformat\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https?://([^/]+\\.)?effectivegatecpm\\.com[/:]"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"/popunder[./?_-]","resource-type":["script"]},"action":{"type":"block"}},
      {"trigger":{"url-filter":".*"},"action":{"type":"css-display-none","selector":".adsbygoogle, [data-ad-slot], #ad-overlay, .ad-overlay, .popunder-overlay, .popup-ad"}}
    ]
    """#
}

@main
final class MongflixAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = MongflixViewController()
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}
