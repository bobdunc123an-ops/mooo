import SwiftUI
import WebKit
import AppIntents
import Combine

@MainActor
final class DailyLimits: ObservableObject {
    private let limit = 3600.0
    private let store = UserDefaults.standard
    private var activeHost: String?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var day = Calendar.current.startOfDay(for: Date())
    @Published private(set) var seconds: [String: Int] = [:]

    init() { update(nil) }

    func left(_ host: String) -> Int { seconds[host] ?? 0 }

    func label(_ host: String) -> String {
        let n = left(host)
        return n == 0 ? "Locked until midnight" :
            String(format: "%d:%02d left today", n / 60, n % 60)
    }

    func update(_ next: String?) {
        let now = Date()
        let tick = ProcessInfo.processInfo.systemUptime
        let today = Calendar.current.startOfDay(for: now)
        let elapsed = max(0, tick - lastTick)
        lastTick = tick
        let previous = activeHost
        activeHost = next
        let oldDay = day
        day = today
        var remaining: [String: Int] = [:]
        for host in ["www.instagram.com", "m.youtube.com", "x.com"] {
            let key = "daily.\(Int(today.timeIntervalSince1970)).\(host)"
            var used = store.double(forKey: key)
            if host == previous && used < limit {
                let charge = today == oldDay ? elapsed : min(elapsed, max(0, now.timeIntervalSince(today)))
                used = min(limit, used + charge)
                store.set(used, forKey: key)
            }
            remaining[host] = max(0, Int(ceil(limit - used)))
        }
        if remaining != seconds { seconds = remaining }
    }
}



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

struct OpenFilteredYouTube: AppIntent {
    static var title: LocalizedStringResource = "Open YouTube in Pause"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PauseRouter.shared.path = ["m.youtube.com"]
        return .result()
    }
}

struct OpenFilteredX: AppIntent {
    static var title: LocalizedStringResource = "Open X in Pause"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PauseRouter.shared.path = ["x.com"]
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
        AppShortcut(
            intent: OpenFilteredYouTube(),
            phrases: ["Open YouTube in \(.applicationName)"],
            shortTitle: "Open YouTube in Pause",
            systemImageName: "play.rectangle"
        )
        AppShortcut(
            intent: OpenFilteredX(),
            phrases: ["Open X in \(.applicationName)"],
            shortTitle: "Open X in Pause",
            systemImageName: "hourglass"
        )
    }
}

@main
@MainActor
struct PauseApp: App {
    @State private var posting = false
    @StateObject private var router = PauseRouter.shared
    @StateObject private var limits = DailyLimits()
    @Environment(\.scenePhase) private var phase
    private let pulse = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private func sample() {
        limits.update(phase == .active ? router.path.last : nil)
    }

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
                        service("Instagram", "Reels, ads & suggestions filtered", "camera", "www.instagram.com")
                        service("YouTube", "Shorts filter", "play.rectangle", "m.youtube.com")
                        service("X", "15-second wait · 2-minute sessions", "hourglass", "x.com")
                        Button("Post Mode", systemImage: "square.and.arrow.up") { posting = true }.buttonStyle(.bordered)
                        Text("Tap with two fingers for controls or to return here.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.7))
                        Spacer()
                    }.padding(24).foregroundStyle(.white)
                }
                .navigationDestination(for: String.self) { host in
                    Browser(host: host).id(host)
                }
            }.tint(.mint)
            .sheet(isPresented: $posting) { PostPanel().environmentObject(limits) }
            .onChange(of: router.path) { _, path in if !path.isEmpty { posting = false } }
            .environmentObject(limits)
            #if SCREEN_LOCK
            .onReceive(pulse) { _ in if phase == .active { ShieldControl.reconcile() } }
            #endif
            .onAppear { sample() }
            .onChange(of: phase) { _, _ in sample() }
            .onChange(of: router.path) { _, _ in sample() }
            .onReceive(pulse) { _ in if phase == .active { sample() } }
        }
    }

    func service(_ name: String, _ detail: String, _ icon: String, _ host: String) -> some View {
        NavigationLink(value: host) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).frame(width: 32).foregroundStyle(.mint)
                VStack(alignment: .leading, spacing: 5) {
                    Text(name).font(.headline)
                    Text(limits.label(host)).font(.caption.bold()).monospacedDigit()
                        .foregroundStyle(limits.left(host) == 0 ? Color.orange : Color.mint)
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
    @EnvironmentObject private var limits: DailyLimits
    @State private var web: WKWebView?
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var controls = false
    @AppStorage("hideExplore") private var hideExplore = false
    @AppStorage("hideInstagramTabs") private var hideTabs = false

    private var backdrop: Color {
        if scheme == .light { return .white }
        if host == "www.instagram.com" { return Color(red: 0.047, green: 0.063, blue: 0.078) }
        return host == "x.com" ? .black : Color(white: 0.06)
    }

    var body: some View {
        if limits.left(host) == 0 {
            VStack(spacing: 18) {
                Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.mint)
                Text("Time’s up").font(.largeTitle.bold())
                Text("You’ve used today’s hour on " + (host == "x.com" ? "X" : host == "m.youtube.com" ? "YouTube" : "Instagram") + ".")
                Text("Your next hour starts at midnight.").foregroundStyle(.secondary)
                Button("Return to Pause") { dismiss() }.buttonStyle(.borderedProminent)
            }
            .multilineTextAlignment(.center).padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.06, green: 0.18, blue: 0.16).ignoresSafeArea())
            .foregroundStyle(.white)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                controls = false
                failure = nil
                web?.pauseAllMediaPlayback(completionHandler: nil)
                web?.stopLoading()
            }
        } else {
        Page(host: host, web: $web, failure: $failure, controls: $controls, hideTabs: hideTabs, hideExplore: hideExplore)
            .background(backdrop.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .accessibilityAction(named: Text("Pause controls")) { controls = true }
            .accessibilityAction(.escape) { dismiss() }
            .confirmationDialog(limits.label(host), isPresented: $controls, titleVisibility: .visible) {
                Button("Back") { web?.goBack() }.disabled(web?.canGoBack != true)
                if host == "x.com" {
                    Button("Check X session") {
                        web?.load(URLRequest(url: URL(string: "https://x.com/home")!, cachePolicy: .reloadIgnoringLocalCacheData))
                    }
                    Button("Open X sign-in") {
                        web?.load(URLRequest(url: URL(string: "https://x.com/i/flow/login")!))
                    }
                }
                Button("Reload") {
                    guard let web else { return }
                    if web.url == nil { web.load(URLRequest(url: URL(string: "https://" + host)!)) }
                    else { web.reload() }
                }
                if host == "www.instagram.com" {
                    Button(hideExplore ? "Show Explore" : "Hide Explore") { hideExplore.toggle() }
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
}

struct Page: UIViewRepresentable {
    let host: String
    @Binding var web: WKWebView?
    @Binding var failure: String?

    @Binding var controls: Bool
    let hideTabs: Bool
    let hideExplore: Bool

    func makeCoordinator() -> Delegate { Delegate(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsPictureInPictureMediaPlayback = false
        config.allowsInlineMediaPlayback = true
        if host == "x.com" { config.defaultWebpagePreferences.preferredContentMode = .mobile }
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
        let start = host == "x.com" ? "https://x.com/home" : "https://" + host
        view.load(URLRequest(url: URL(string: start)!))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        let delegate = context.coordinator
        if delegate.page.hideTabs != hideTabs || delegate.page.hideExplore != hideExplore {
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
              document.documentElement.toggleAttribute('data-pause-explore', \(page.hideExplore ? "true" : "false"));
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
                if page.host == "x.com" && ["accounts.google.com", "appleid.apple.com", "account.apple.com"].contains(host) {
                    page.failure = "Use X’s own sign-in with your username and password here. A separate browser sign-in cannot transfer its session to Pause."
                } else if action.navigationType == .linkActivated { UIApplication.shared.open(url) }
                else { page.failure = "This page requires another site. Try signing in through Safari instead. Safari sessions stay separate." }
                return
            }
            if action.targetFrame == nil {
                decisionHandler(.cancel)
                view.load(action.request)
            } else { decisionHandler(.allow) }
        }
        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let failure = error as NSError
            if failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled { return }
            // WebKit reports interrupted policy changes during redirects and same-window handoffs.
            if page.host == "x.com" && failure.domain == "WebKitErrorDomain" && failure.code == 102 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak view, weak self] in
                    guard let view, !view.isLoading, view.url == nil, let self,
                          self.page.failure == nil else { return }
                    self.page.failure = "X interrupted the redirect. Tap with two fingers and choose Check X session."
                }
                return
            }
            page.failure = error.localizedDescription
        }
    }
}

enum PostService: String, AppEnum, CaseIterable {
    case instagram, youtube, twitter
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Social app"
    static var caseDisplayRepresentations: [PostService: DisplayRepresentation] = [
        .instagram: "Instagram", .youtube: "YouTube", .twitter: "X"
    ]
    var host: String {
        switch self {
        case .instagram: return "www.instagram.com"
        case .youtube: return "m.youtube.com"
        case .twitter: return "x.com"
        }
    }
    var label: String {
        switch self {
        case .instagram: return "Instagram"
        case .youtube: return "YouTube"
        case .twitter: return "X"
        }
    }
}

enum PostWindow {
    static var end: Date { Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "postEnd")) }
    static func active(_ service: PostService) -> Bool {
        UserDefaults.standard.string(forKey: "postService") == service.rawValue && end > Date()
    }
}

struct ShouldOpenPause: AppIntent {
    static var title: LocalizedStringResource = "Should Open Pause"
    @Parameter(title: "Social app") var service: PostService
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        return .result(value: !PostWindow.active(service))
    }
}

extension DailyLimits {
    func reserve(_ service: PostService) -> Bool {
        update(nil)
        let store = UserDefaults.standard
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let key = "daily.\(Int(start.timeIntervalSince1970)).\(service.host)"
        guard PostWindow.end <= now, store.double(forKey: key) <= 3300,
              let midnight = Calendar.current.date(byAdding: .day, value: 1, to: start),
              now.addingTimeInterval(300) <= midnight else { return false }
        store.set(store.double(forKey: key) + 300, forKey: key)
        store.set(service.rawValue, forKey: "postService")
        store.set(now.addingTimeInterval(300).timeIntervalSince1970, forKey: "postEnd")
        update(nil)
        return true
    }
}

struct PostPanel: View {
    @EnvironmentObject var limits: DailyLimits
    @Environment(\.dismiss) var dismiss
    @State private var service = PostService.instagram
    @State private var problem = ""
    var body: some View {
        NavigationStack {
            Form {
                #if SCREEN_LOCK
                ShieldSetup(service: service)
                #else
                Section {
                    Text("Requires a Shortcuts automation for each app. Redirects resume on the next open. An app already on screen stays open.")
                }
                #endif
                Section("Post Mode") {
                    Picker("App", selection: $service) {
                        ForEach(PostService.allCases, id: \.self) { s in Text(s.label).tag(s) }
                    }
                    Text(limits.label(service.host))
                    Text("Five minutes are deducted immediately, even if you finish early. Open the original app yourself after starting.")
                    TimelineView(.periodic(from: .now, by: 1)) { clock in
                        if let current = PostService.allCases.first(where: { PostWindow.active($0) }), PostWindow.end > clock.date {
                            HStack {
                                Text(current.label)
                                Spacer()
                                Text(PostWindow.end, style: .timer).monospacedDigit()
                            }
                            Button("End Post Mode now") {
                                #if SCREEN_LOCK
                                ShieldControl.restore()
                                #endif
                                UserDefaults.standard.removeObject(forKey: "postEnd")
                            }
                        } else {
                            Button("Start 5 minutes for " + service.label) {
                                problem = ""
                                #if SCREEN_LOCK
                                do { try ShieldControl.prepare(service) }
                                catch { problem = error.localizedDescription; return }
                                #endif
                                guard limits.reserve(service) else {
                                    problem = "You need five minutes left today and five minutes before midnight."
                                    return
                                }
                                #if SCREEN_LOCK
                                ShieldControl.unlock(service)
                                #endif
                            }.disabled(limits.left(service.host) < 300)
                        }
                    }
                    if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
                }
            }.navigationTitle("Post Mode")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
