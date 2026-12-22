import UIKit
import WebKit

final class MongflixViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    private let assets = Bundle.main.bundleURL.appendingPathComponent("WebAssets", isDirectory: true)
    private var page: URL { assets.appendingPathComponent("index.html") }

    private let status = UILabel()
    private let retry = UIButton(type: .system)
    private let launchPanel = UIStackView()
    private var launchTimeout: DispatchWorkItem?
    private var appView: WKWebView!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 13/255, green: 11/255, blue: 20/255, alpha: 1)
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        // A player is created only after the user chooses a movie or episode.
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.addUserScript(WKUserScript(
            source: "window.mongflixNativePlayer = true;",
            injectionTime: .atDocumentStart, forMainFrameOnly: true
        ))
        config.userContentController.addUserScript(WKUserScript(
            source: Self.inlinePlayback, injectionTime: .atDocumentStart, forMainFrameOnly: false
        ))

        let webView = WKWebView(frame: .zero, configuration: config)
        appView = webView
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

        status.textColor = .white
        status.textAlignment = .center
        status.numberOfLines = 0
        status.font = .preferredFont(forTextStyle: .headline)
        retry.setTitle("Try again", for: .normal)
        retry.tintColor = UIColor(red: 0.78, green: 0.67, blue: 1, alpha: 1)
        retry.addTarget(self, action: #selector(loadApp), for: .touchUpInside)
        launchPanel.axis = .vertical
        launchPanel.spacing = 12
        launchPanel.addArrangedSubview(status)
        launchPanel.addArrangedSubview(retry)
        launchPanel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(launchPanel)
        NSLayoutConstraint.activate([
            launchPanel.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            launchPanel.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
            launchPanel.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -40),
            retry.widthAnchor.constraint(greaterThanOrEqualToConstant: 110)
        ])

        // The local passcode screen has no dependency on network filters.
        loadApp()
        let ruleStore: WKContentRuleListStore? = WKContentRuleListStore.default()
        ruleStore?.compileContentRuleList(
            forIdentifier: "MongflixPlayer", encodedContentRuleList: Self.contentRules
        ) { [weak webView] rules, error in
            if let rules = rules {
                webView?.configuration.userContentController.add(rules)
            } else if let error = error {
                NSLog("Mongflix content filter unavailable: %@", error.localizedDescription)
            }
        }
    }

    @objc private func loadApp() {
        launchTimeout?.cancel()
        launchPanel.isHidden = false
        status.text = "Opening Mongflix…"
        retry.isHidden = true
        guard FileManager.default.fileExists(atPath: page.path) else {
            showFailure("Mongflix is missing its web assets. Reinstall the app.")
            return
        }
        let timeout = DispatchWorkItem { [weak self] in
            // Let a slow first render finish even after offering a retry.
            self?.status.text = "Mongflix is taking longer to open."
            self?.retry.isHidden = false
        }
        launchTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
        appView.isHidden = false
        appView.loadFileURL(page, allowingReadAccessTo: assets)
    }

    private func showFailure(_ message: String) {
        launchTimeout?.cancel()
        appView.isHidden = true
        launchPanel.isHidden = false
        status.text = message
        retry.isHidden = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        launchTimeout?.cancel()
        launchPanel.isHidden = true
        webView.isHidden = false
        #if MONGFLIX_PLAYBACK_TEST && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--check-playback") { checkPlayback() }
        #endif
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        guard !launchPanel.isHidden else { return }
        showFailure("Mongflix couldn’t open. " + error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard !launchPanel.isHidden else { return }
        showFailure("Mongflix couldn’t load. " + error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadApp()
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
            // iOS can present the same app bundle with a /var or /private/var prefix.
            // Only allow the local entry point inside the folder granted to loadFileURL.
            let isApp = url.isFileURL && url.lastPathComponent == page.lastPathComponent
                && url.deletingLastPathComponent().lastPathComponent == assets.lastPathComponent
            decisionHandler(isApp ? .allow : .cancel)
            return
        }

        // A player can embed another secure player on a different host.
        // Still reject new windows, links, forms, downloads and app URL schemes.
        switch action.navigationType {
        case .linkActivated, .formSubmitted, .formResubmitted:
            decisionHandler(.cancel)
            return
        default:
            break
        }
        if #available(iOS 14.5, *), action.shouldPerformDownload {
            decisionHandler(.cancel)
            return
        }
        let host = url.host?.lowercased() ?? ""
        let provider = host == "player.vidfast.vc"
        let secureFrame = url.scheme == "https" && (provider || !action.sourceFrame.isMainFrame)
        let emptyFrame = url.absoluteString == "about:blank" || url.absoluteString == "about:srcdoc"
        decisionHandler(secureFrame || emptyFrame ? .allow : .cancel)
    }

    // WebKit fires iframe.onload even for a provider error document. Only relay
    // the status of the selected movie/episode, never other requests or headers.
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        defer { decisionHandler(.allow) }
        guard !response.isForMainFrame, let http = response.response as? HTTPURLResponse,
              let url = http.url, url.scheme == "https", url.host == "player.vidfast.vc",
              url.path.hasPrefix("/movie/") || url.path.hasPrefix("/tv/"),
              let data = try? JSONEncoder().encode(url.absoluteString),
              let source = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("playerResponse(\(source), \(http.statusCode))")
    }

    // Player scripts create video elements after the initial frame has loaded.
    private static let inlinePlayback = #"""
    (() => {
      if (window === window.top) return;
      // Only signal actual video playback. A frame load can also be an error page.
      document.addEventListener('playing', event => {
        if (event.target instanceof HTMLVideoElement) {
          window.top.postMessage({type: 'mongflix-playing'}, '*');
        }
      }, true);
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
