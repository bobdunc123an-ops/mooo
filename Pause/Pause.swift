import SwiftUI
import WebKit

@main
struct PauseApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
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
                        Spacer()
                    }.padding(24).foregroundStyle(.white)
                }
            }.tint(.mint)
        }
    }

    func service(_ name: String, _ detail: String, _ icon: String, _ host: String) -> some View {
        NavigationLink {
            Browser(host: host)
        } label: {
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
    var body: some View {
        Page(host: host, web: $web, failure: $failure)
            .navigationTitle(host)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Previous page", systemImage: "chevron.backward") {
                        web?.goBack()
                    }
                    Button("Reload", systemImage: "arrow.clockwise") {
                        guard let web else { return }
                        if web.url == nil { web.load(URLRequest(url: URL(string: "https://" + host)!)) }
                        else { web.reload() }
                    }
                }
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
        view.allowsBackForwardNavigationGestures = true
        DispatchQueue.main.async { web = view }
        view.load(URLRequest(url: URL(string: "https://" + host)!))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Delegate) {
        view.pauseAllMediaPlayback(completionHandler: nil)
        view.stopLoading()
        view.navigationDelegate = nil
        coordinator.page.web = nil
    }

    @MainActor final class Delegate: NSObject, WKNavigationDelegate {
        let page: Page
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
