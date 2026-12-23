import SwiftUI
import WebKit

struct ContentView: View {
    private let startURL = URL(string: "https://pkskabtangerang.id/yaumiyah/anggota/login_anggota.php")!

    @State private var estimatedProgress: Double = 0.0
    @State private var isLoading: Bool = true
    @State private var canGoBack: Bool = false
    @State private var canGoForward: Bool = false
    @State private var errorMessage: String? = nil
    @State private var reloadTrigger: Int = 0
    @State private var navAction: WebNavAction = .none

    var body: some View {
        NavigationStack {
            ZStack {
                YaumiyahWebView(
                    url: startURL,
                    estimatedProgress: $estimatedProgress,
                    isLoading: $isLoading,
                    canGoBack: $canGoBack,
                    canGoForward: $canGoForward,
                    errorMessage: $errorMessage,
                    reloadTrigger: reloadTrigger,
                    navAction: $navAction
                )
                .ignoresSafeArea(.container, edges: .bottom)

                if isLoading && estimatedProgress < 0.95 {
                    VStack {
                        ProgressView(value: estimatedProgress, total: 1.0)
                            .progressViewStyle(.linear)
                        Spacer()
                    }
                }

                if let errorMessage = errorMessage, !isLoading {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text("Gagal Memuat Halaman")
                            .font(.headline)
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Button("Coba Lagi") {
                            self.errorMessage = nil
                            reloadTrigger += 1
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Yaumiyah")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { navAction = .back } label: { Image(systemName: "chevron.left") }
                        .disabled(!canGoBack)
                    Button { navAction = .forward } label: { Image(systemName: "chevron.right") }
                        .disabled(!canGoForward)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        errorMessage = nil
                        navAction = .reload
                    } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }
}

enum WebNavAction { case none, back, forward, reload }

struct YaumiyahWebView: UIViewRepresentable {
    let url: URL
    @Binding var estimatedProgress: Double
    @Binding var isLoading: Bool
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var errorMessage: String?
    let reloadTrigger: Int
    @Binding var navAction: WebNavAction

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore.default()
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = (webView.customUserAgent ?? "") + " YaumiyaHApp/iOS vc/1"

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.handleRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        context.coordinator.webViewRef = webView
        context.coordinator.progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { wv, _ in
            DispatchQueue.main.async { self.estimatedProgress = wv.estimatedProgress }
        }

        context.coordinator.load(url: url, in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            context.coordinator.load(url: url, in: webView)
        }
        switch navAction {
        case .back:    if webView.canGoBack { webView.goBack() };    DispatchQueue.main.async { navAction = .none }
        case .forward: if webView.canGoForward { webView.goForward() }; DispatchQueue.main.async { navAction = .none }
        case .reload:  webView.reload();                              DispatchQueue.main.async { navAction = .none }
        case .none:    break
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let parent: YaumiyahWebView
        weak var webViewRef: WKWebView?
        var progressObservation: NSKeyValueObservation?
        var lastReloadTrigger: Int = 0

        init(_ parent: YaumiyahWebView) { self.parent = parent }

        func load(url: URL, in webView: WKWebView) {
            var req = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30)
            req.setValue("1", forHTTPHeaderField: "X-Yaumiyah-App")
            parent.isLoading = true
            parent.errorMessage = nil
            webView.load(req)
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            sender.endRefreshing()
            webViewRef?.reload()
        }

        private func syncState(_ webView: WKWebView) {
            DispatchQueue.main.async {
                self.parent.canGoBack = webView.canGoBack
                self.parent.canGoForward = webView.canGoForward
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = true; self.parent.errorMessage = nil }
            syncState(webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.isLoading = false; self.parent.estimatedProgress = 1.0 }
            webView.scrollView.refreshControl?.endRefreshing()
            syncState(webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleError(error, webView: webView)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            handleError(error, webView: webView)
        }

        private func handleError(_ error: Error, webView: WKWebView) {
            webView.scrollView.refreshControl?.endRefreshing()
            DispatchQueue.main.async { self.parent.isLoading = false; self.parent.errorMessage = error.localizedDescription }
            syncState(webView)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let targetURL = navigationAction.request.url else { decisionHandler(.allow); return }
            let scheme = (targetURL.scheme ?? "").lowercased()
            let host = (targetURL.host ?? "").lowercased()
            if ["tel", "mailto", "sms"].contains(scheme) || host.contains("wa.me") || host.contains("api.whatsapp.com") {
                UIApplication.shared.open(targetURL)
                decisionHandler(.cancel)
                return
            }
            if navigationAction.targetFrame == nil, !host.contains("pkskabtangerang.id") {
                UIApplication.shared.open(targetURL)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let targetURL = navigationAction.request.url { UIApplication.shared.open(targetURL) }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = UIAlertController(title: "Yaumiyah", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            presentAlert(alert)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: "Yaumiyah", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "Ya", style: .default) { _ in completionHandler(true) })
            presentAlert(alert)
        }

        private func presentAlert(_ alert: UIAlertController) {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            var top = root
            while let presented = top.presentedViewController { top = presented }
            top.present(alert, animated: true)
        }
    }
}
