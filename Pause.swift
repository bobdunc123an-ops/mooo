import SwiftUI
import WebKit
import AppIntents

@MainActor
final class PauseRouter: ObservableObject {
    static let shared = PauseRouter()
    @Published var path: [String] = []
}

struct OpenFilteredInstagram: AppIntent {
    static var title: LocalizedStringResource = "Open Instagram in Pause"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PauseRouter.shared.path = ["www.instagram.com"]
        return .result()
    }
}

struct PauseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenFilteredInstagram(),
            phrases: ["Open Instagram in \(.applicationName)"],
            shortTitle: "Open Instagram in Pause",
            systemImageName: "camera"
        )
    }
}

@main
@MainActor
struct PauseApp: App {
    @StateObject private var router = PauseRouter.shared
    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $router.path) {
                ZStack {
                    Color(red: 0.06, green: 0.18, blue: 0.16).ignoresSafeArea()
                    VStack(alignment: .leading, spacing: 16) {
                        Label("PAUSE", systemImage: "pause.fill").tracking(3).bold().foregroundStyle(.mint)
                        Spacer()
                        Text("What are you\nhere for?").font(.system(size: 39, weight: .bold, design: .rounded))
                            .padding(.bottom, 16)
                        service("Instagram", "Reels filter", "camera", "www.instagram.com")
                        service("YouTube", "Shorts filter", "play.rectangle", "m.youtube.com")
                        service("X", "15-second wait · 2 minutes per visit", "hourglass", "x.com")
                        Text("Tap with two fingers for controls or to return here.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.7))
                        Spacer()
                    }.padding(24).foregroundStyle(.white)
                }
                .navigationDestination(for: String.self) { host in
                    Browser(host: host).id(host)
                }
            }.tint(.mint)
        }
    }

    func service(_ name: String, _ detail: String, _ icon: String, _ host: String) -> some View {
        NavigationLink(value: host) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).frame(width: 32).foregroundStyle(.mint)
                VStack(alignment: .leading, spacing: 5) {
                    Text(name).font(.headline)
                    Text(detail).font(.caption).opacity(0.8)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }.padding(18).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.plain)
    }
}

struct Browser: View {
    let host: String
    @State private var web: WKWebView?
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var controls = false
    @AppStorage("hideInstagramTabs") private var hideTabs = false

    private var backdrop: Color {
        if scheme == .light { return .white }
        if host == "www.instagram.com" { return Color(red: 0.047, green: 0.063, blue: 0.078) }
        return host == "x.com" ? .black : Color(white: 0.06)
    }

    var body: some View {
        Page(host: host, web: $web, failure: $failure, controls: $controls, hideTabs: hideTabs)
            .background(backdrop.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .accessibilityAction(named: Text("Pause controls")) { controls = true }
            .accessibilityAction(.escape) { dismiss() }
            .confirmationDialog("Pause", isPresented: $controls, titleVisibility: .visible) {
                Button("Back") { web?.goBack() }.disabled(web?.canGoBack != true)
                Button("Reload") {
                    guard let web else { return }
                    if web.url == nil { web.load(URLRequest(url: URL(string: "https://" + host)!)) }
                    else { web.reload() }
                }
                if host == "www.instagram.com" {
                    Button(hideTabs ? "Show Instagram tabs" : "Hide Instagram tabs") { hideTabs.toggle() }
                }
                Button("Return to Pause") { dismiss() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Page unavailable", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK") { failure = nil }
            } message: { Text(failure ?? "") }
    }
}

struct Page: UIViewRepresentable {
    let host: String
    @Binding var web: WKWebView?
    @Binding var failure: String?

    @Binding var controls: Bool
    let hideTabs: Bool

    func makeCoordinator() -> Delegate { Delegate(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        guard let file = Bundle.main.url(forResource: "Filter", withExtension: "js"),
              let script = try? String(contentsOf: file, encoding: .utf8) else {
            DispatchQueue.main.async { failure = "Filter.js is missing from the app bundle." }
            return WKWebView()
        }
        config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.showsVerticalScrollIndicator = false
        view.scrollView.showsHorizontalScrollIndicator = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Delegate.showControls))
        tap.numberOfTouchesRequired = 2
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        view.allowsBackForwardNavigationGestures = true
        DispatchQueue.main.async { web = view }
        view.load(URLRequest(url: URL(string: "https://" + host)!))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        let delegate = context.coordinator
        if delegate.page.hideTabs != hideTabs {
            delegate.page = self
            delegate.applyTabs(view)
        }
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: Delegate) {
        view.pauseAllMediaPlayback(completionHandler: nil)
        view.stopLoading()
        view.navigationDelegate = nil
        coordinator.page.web = nil
    }

    @MainActor final class Delegate: NSObject, WKNavigationDelegate, UIGestureRecognizerDelegate {
        var page: Page
        @objc func showControls() { page.controls = true }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            applyTabs(webView)
        }
        func applyTabs(_ view: WKWebView) {
            guard page.host == "www.instagram.com" else { return }
            let script = """
            (() => {
              const key = 'data-pause-tabs';
              window.pauseTabObserver?.disconnect();
              window.removeEventListener('resize', window.pauseScan);
              document.querySelectorAll('['+key+']').forEach(n => n.removeAttribute(key));
              document.getElementById('pause-tab-style')?.remove();
              if (!\(page.hideTabs ? "true" : "false")) return;
              const style = document.createElement('style');
              style.id = 'pause-tab-style';
              style.textContent = '[data-pause-tabs]{visibility:hidden!important;pointer-events:none!important}';
              document.head.append(style);
              let pending = false;
              window.pauseScan = () => {
                if (pending) return;
                pending = true;
                requestAnimationFrame(() => {
                  pending = false;
                  if (!style.isConnected) return;
                  const matches = new Set();
                  for (const link of document.querySelectorAll('a[href^="/direct/"],a[href="/"]')) {
                    for (let n = link.parentElement; n && n !== document.body; n = n.parentElement) {
                      if (n.querySelectorAll('a[href]').length < 3) continue;
                      const r = n.getBoundingClientRect();
                      if (r.height > 110) break;
                      if (r.height >= 30 && r.width >= innerWidth * .72 &&
                          Math.abs(innerHeight-r.bottom) < 38 && n.querySelector('a[href="/"]') &&
                          n.querySelector('a[href^="/direct/"],a[href^="/explore"]')) {
                        matches.add(n);
                      }
                    }
                  }
                  document.querySelectorAll('['+key+']').forEach(n => {
                    if (!matches.has(n)) n.removeAttribute(key);
                  });
                  matches.forEach(n => n.setAttribute(key, ''));
                });
              };
              window.pauseTabObserver = new MutationObserver(window.pauseScan);
              window.pauseTabObserver.observe(document.body, {childList:true,subtree:true});
              window.addEventListener('resize', window.pauseScan);
              window.pauseScan();
            })();
            """
            view.evaluateJavaScript(script, in: nil, in: .defaultClient, completionHandler: nil)
        }
        init(_ page: Page) { self.page = page }
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
            guard let url = action.request.url, url.scheme == "https", let host = url.host?.lowercased() else {
                decisionHandler(.cancel); return
            }
            let domains = page.host == "x.com" ? ["x.com", "twitter.com"] :
                [page.host == "www.instagram.com" ? "instagram.com" : "youtube.com"]
            guard domains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else {
                decisionHandler(.cancel)
                if action.navigationType == .linkActivated { UIApplication.shared.open(url) }
                else { page.failure = "This page requires another site. Try signing in through Safari instead. Safari sessions stay separate." }
                return
            }
            if action.targetFrame == nil {
                decisionHandler(.cancel)
                view.load(action.request)
            } else { decisionHandler(.allow) }
        }
        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { page.failure = error.localizedDescription }
        }
    }
}
