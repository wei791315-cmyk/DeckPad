// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Built-in Steam Store Browser for 13-inch iPad Pro
import SwiftUI
import WebKit

@MainActor
final class DeckPadStoreBrowserModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var pageTitle = "Steam 商店"
    @Published var loadError: String?

    fileprivate weak var webView: WKWebView?
    private var observations: [NSKeyValueObservation] = []

    static let homeURL = URL(string: "https://store.steampowered.com/?l=schinese")!
    static let topSellingURL = URL(string: "https://store.steampowered.com/charts/topselling/global?l=schinese")!
    static let specialsURL = URL(string: "https://store.steampowered.com/specials?l=schinese")!
    static let freeToPlayURL = URL(string: "https://store.steampowered.com/genre/Free%20to%20Play/?l=schinese")!

    func attach(_ webView: WKWebView) {
        self.webView = webView
        observations = [
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoForward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.isLoading = view.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.progress = view.estimatedProgress }
            },
            webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    if let t = view.title, !t.isEmpty { self?.pageTitle = t }
                }
            }
        ]
    }

    func load(_ url: URL) {
        loadError = nil
        webView?.load(URLRequest(url: url))
    }

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() {
        loadError = nil
        if webView?.url != nil {
            webView?.reload()
        } else {
            load(Self.homeURL)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        Task { @MainActor in self.loadError = nil }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        Task { @MainActor in self.loadError = error.localizedDescription }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        Task { @MainActor in self.loadError = error.localizedDescription }
    }

    nonisolated func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            Task { @MainActor in webView.load(URLRequest(url: url)) }
        }
        return nil
    }
}

private struct DeckPadStoreWebContainer: UIViewRepresentable {
    @ObservedObject var browser: DeckPadStoreBrowserModel

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = browser
        web.uiDelegate = browser
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 1)
        web.scrollView.backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 1)
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        browser.attach(web)
        web.load(URLRequest(url: DeckPadStoreBrowserModel.homeURL))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct DeckPadStoreView: View {
    let metrics: DeckPadMetrics
    let onSyncAndOpenLibrary: () -> Void

    @StateObject private var browser = DeckPadStoreBrowserModel()

    var body: some View {
        VStack(spacing: 0) {
            storeToolbar
            if browser.isLoading {
                ProgressView(value: max(0.08, browser.progress))
                    .progressViewStyle(.linear)
                    .tint(DeckPadTheme.cyan)
                    .frame(height: 2)
            } else {
                Divider().overlay(DeckPadTheme.strokeSubtle)
            }

            ZStack {
                DeckPadStoreWebContainer(browser: browser)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let err = browser.loadError {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 38))
                            .foregroundStyle(DeckPadTheme.amber)
                        Text("暂时无法加载 Steam 商店")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("\(err)\n（建议先开启 UU 加速器或代理后再点重试）")
                            .font(.system(size: 13))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 460)
                        Button {
                            browser.reload()
                        } label: {
                            Label("重新加载商店", systemImage: "arrow.clockwise")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .background(DeckPadTheme.accentGradient, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(32)
                    .background(DeckPadTheme.bgObsidian.opacity(0.92), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                }
            }
        }
    }

    private var storeToolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                navIconButton("chevron.left", disabled: !browser.canGoBack) { browser.goBack() }
                navIconButton("chevron.right", disabled: !browser.canGoForward) { browser.goForward() }
                navIconButton("arrow.clockwise", disabled: false) { browser.reload() }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    quickLinkPill("精选首页", symbol: "sparkles", url: DeckPadStoreBrowserModel.homeURL)
                    quickLinkPill("热销榜", symbol: "flame.fill", url: DeckPadStoreBrowserModel.topSellingURL)
                    quickLinkPill("特惠折扣", symbol: "tag.fill", url: DeckPadStoreBrowserModel.specialsURL)
                    quickLinkPill("免费游戏", symbol: "gift.fill", url: DeckPadStoreBrowserModel.freeToPlayURL)
                }
            }

            Spacer(minLength: 8)

            Button {
                Task { await SteamStore.shared.refresh(interactive: true) }
                onSyncAndOpenLibrary()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text("买完去库里下载")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(DeckPadTheme.accentGradient, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.26))
    }

    private func navIconButton(_ symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(disabled ? DeckPadTheme.textMuted : .white)
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(disabled ? 0.04 : 0.10), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func quickLinkPill(_ title: String, symbol: String, url: URL) -> some View {
        Button { browser.load(url) } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(DeckPadTheme.cardElevated, in: Capsule())
                .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
