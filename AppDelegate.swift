import UIKit
import WebKit

final class MongflixViewController: UIViewController {
    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }
}

@main
final class MongflixAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = MongflixViewController()
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 11.0/255.0, green: 4.0/255.0, blue: 22.0/255.0, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        controller.view.backgroundColor = webView.backgroundColor
        controller.view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: controller.view.topAnchor),
            webView.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor)
        ])
        let assets = Bundle.main.bundleURL.appendingPathComponent("WebAssets", isDirectory: true)
        let page = assets.appendingPathComponent("index.html")
        if FileManager.default.fileExists(atPath: page.path) {
            webView.loadFileURL(page, allowingReadAccessTo: assets)
        } else {
            let message = "<h1>Missing Mongflix files</h1><p>WebAssets/index.html was not included in the build.</p>"
            webView.loadHTMLString(message, baseURL: nil)
        }
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}
