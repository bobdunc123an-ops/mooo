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
    @State private var inbox = false
    @State private var pending: [SafariPost] = []
    @UIApplicationDelegateAdaptor(RescueDelegate.self) private var rescueDelegate
    @State private var lifeline = false
    @AppStorage("instagramDMOnly") private var dmOnly = false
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
                        HStack {
                            Label("PAUSE", systemImage: "pause.fill").tracking(3).bold().foregroundStyle(.mint)
                            Spacer()
                            Button("Lifeline", systemImage: "lifepreserver") { lifeline = true }
                        }
                        Spacer()
                        Text("What are you\nhere for?").font(.system(size: 39, weight: .bold, design: .rounded))
                            .padding(.bottom, 16)
                        service(dmOnly ? "Instagram DMs" : "Instagram", dmOnly ? "Inbox and existing conversations" : "Reels, ads & suggestions filtered", dmOnly ? "bubble.left.and.bubble.right" : "camera", "www.instagram.com")
                        Toggle("Instagram DMs only", isOn: $dmOnly)
                            .font(.subheadline.weight(.medium)).tint(.mint).padding(.horizontal, 6)
                        service("YouTube", "Shorts filter", "play.rectangle", "m.youtube.com")
                        service("X", "15-second wait · 2-minute sessions", "hourglass", "x.com")
                        HStack {
                            Button("Post Mode", systemImage: "square.and.arrow.up") { posting = true }
                            Button("Safari", systemImage: "safari") { inbox = true }
                        }.buttonStyle(.bordered)
                        Text("Tap with two fingers for controls or to return here.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.7))
                        Spacer()
                    }.padding(24).foregroundStyle(.white)
                }
                .navigationDestination(for: String.self) { host in
                    Browser(host: host).id(host)
                }
            }.tint(.mint)
            .sheet(isPresented: $inbox, onDismiss: { pending = [] }) { SafariInbox(pending: $pending) }
            .sheet(isPresented: $posting) { PostPanel().environmentObject(limits) }
            .onChange(of: router.path) { _, path in if !path.isEmpty { posting = false } }
            .environmentObject(limits)
            #if SCREEN_LOCK
            .onReceive(pulse) { _ in if phase == .active { ShieldControl.reconcile() } }
            #endif
            .onOpenURL { url in
                if url.scheme == "pauserescue83921", url.host == "batch",
                   url.absoluteString.count < 1024,
                   let paths = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "posts" })?.value {
                    let rows = paths.components(separatedBy: ",").map { SafariPost(path: $0, text: "") }
                    if SafariPost.valid(rows) {
                        posting = false
                        pending = rows
                        inbox = true
                    }
                }
                if url.scheme == "pauserescue83921" && url.host == "exit" { Rescue.exit() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .init(Rescue.id))) { _ in
                posting = false
                lifeline = false
            }
            .alert("Instagram Lifeline", isPresented: $lifeline) {
                Button("Enable reminders") {
                    Task {
                        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                    }
                }
                Button("Stop Lifeline") { Task { await Rescue.stop() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Enable notifications, then add Start Instagram Lifeline and Stop Instagram Lifeline to Instagram’s open and close automations in Shortcuts.")
            }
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
    @AppStorage("instagramDMOnly") private var dmOnly = false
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
        Page(host: host, web: $web, failure: $failure, controls: $controls, hideTabs: hideTabs, hideExplore: hideExplore, inboxOnly: dmOnly && host == "www.instagram.com")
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
                    if web.url == nil { web.load(URLRequest(url: dmOnly && host == "www.instagram.com" ? Page.inbox : URL(string: "https://" + host)!)) }
                    else { web.reload() }
                }
                if host == "www.instagram.com" {
                    if dmOnly {
                        Button("Return to inbox") { web?.load(URLRequest(url: Page.inbox)) }
                    } else {
                    Button(hideExplore ? "Show Explore" : "Hide Explore") { hideExplore.toggle() }
                    Button(hideTabs ? "Show Instagram tabs" : "Hide Instagram tabs") { hideTabs.toggle() }
                    }
                }
                Button("Return to Pause") { dismiss() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Page unavailable", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                if host == "x.com" {
                    Button("Retry X") {
                        web?.load(URLRequest(url: URL(string: "https://x.com/")!, cachePolicy: .reloadIgnoringLocalCacheData))
                    }
                    Button("Open X sign-in") {
                        web?.load(URLRequest(url: URL(string: "https://x.com/i/flow/login")!, cachePolicy: .reloadIgnoringLocalCacheData))
                    }
                    Button("Return to Pause", role: .cancel) { dismiss() }
                } else {
                    Button("OK") { failure = nil }
                }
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
    let inboxOnly: Bool
    static let inbox = URL(string: "https://www.instagram.com/direct/inbox/")!
    static let inboxScript = #"""
(() => {
  if (window !== top || !/^(www\.|m\.)?instagram\.com$/.test(location.hostname)) return;
  const inbox = 'https://www.instagram.com/direct/inbox/';
  const chat = p => /^\/direct\/(?:inbox|t\/[\w.-]+)\/?$/.test(p);
  const auth = p => /^\/(?:accounts\/(?:login|onetap|two_factor|confirm_email|password|suspended)|challenge|checkpoint|auth_platform|privacy\/consent|consent)(?:\/|$)/.test(p);
  const safe = u => u.protocol==='https:' && /^(www\.|m\.)?instagram\.com$/.test(u.hostname) && (chat(u.pathname)||auth(u.pathname));
  const style = document.createElement('style');
  style.textContent = `
    html[data-inbox-mode] :is(a[href="/"],a[href^="/explore"],a[href^="/stories/"],a[href^="/reels"],a[href^="/direct/new"],a[href^="/direct/requests"],a[href^="/accounts/activity"],[aria-label="New message" i],[aria-label="Compose" i],nav:has(a[href="/"]):has(a[href^="/explore"]),[role="navigation"]:has(a[href="/"]):has(a[href^="/reels"])) {display:none!important}
    html[data-inbox-mode] :is(button,[role="button"]):has([aria-label="New message" i]) {display:none!important}
  `;
  let redirecting = false;
  function check(){
    if (!document.documentElement) return;
    if (!style.isConnected) document.documentElement.append(style);
    document.documentElement.toggleAttribute('data-inbox-mode',chat(location.pathname));
    if (!safe(location) && !redirecting) {
      redirecting=true;
      document.documentElement.style.visibility='hidden';
      location.replace(inbox);
    }
  }
  document.addEventListener('click',e=>{
    const a=e.target.closest?.('a[href]');
    if (!a || safe(new URL(a.href,location.href))) return;
    e.preventDefault();e.stopImmediatePropagation();
    if (a.getAttribute('href')==='/' && chat(location.pathname)) location.replace(inbox);
  },true);
  addEventListener('popstate',check);
  addEventListener('pageshow',check);
  check();setInterval(check,150);
})();
"""#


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
        config.userContentController.addUserScript(WKUserScript(source: inboxOnly ? Page.inboxScript : script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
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
        let start = inboxOnly ? Page.inbox.absoluteString : "https://" + host + "/"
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
        private var committed = false
        private var retried = false
        private var generation = 0

        func webView(_ view: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            generation += 1
        }

        func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) {
            committed = true
            generation += 1
        }

        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            committed = false
            generation += 1
            page.failure = "The web page stopped responding. Please reload it."
        }

        @objc func showControls() { page.controls = true }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            applyTabs(webView)
        }
        func applyTabs(_ view: WKWebView) {
            guard page.host == "www.instagram.com", !page.inboxOnly else { return }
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
            if page.inboxOnly {
                let path = url.path
                let allowedHost = ["www.instagram.com", "instagram.com", "m.instagram.com"].contains(host)
                let chat = path.range(of: #"^/direct/(inbox|t/[\w.-]+)/?$"#, options: .regularExpression) != nil
                let auth = path.range(of: #"^/(accounts/(login|onetap|two_factor|confirm_email|password|suspended)|challenge|checkpoint|auth_platform|privacy/consent|consent)(/|$)"#, options: .regularExpression) != nil
                if !allowedHost || !(chat || auth) {
                    decisionHandler(.cancel)
                    if allowedHost && (path == "/" || path.isEmpty) {
                        view.load(URLRequest(url: Page.inbox))
                    } else if view.url == nil {
                        page.failure = "Sign in with DMs only switched off, then enable it again."
                    }
                    return
                }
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
            let cancelled = failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled
            let interrupted = failure.domain == "WebKitErrorDomain" && failure.code == 102
            if page.host == "x.com" && (interrupted || cancelled) {
                // A redirect can cancel an earlier request. Never replace an active page
                // or replay a submitted form. Only retry a blank initial navigation.
                let attempt = generation
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self, weak view] in
                    guard let self, let view, !self.committed, !view.isLoading,
                          self.generation == attempt, self.page.failure == nil,
                          view.navigationDelegate === self else { return }
                    if !self.retried {
                        self.retried = true
                        self.generation += 1
                        let request = URLRequest(url: URL(string: "https://x.com/i/flow/login")!,
                                                 cachePolicy: .reloadIgnoringLocalCacheData,
                                                 timeoutInterval: 25)
                        view.load(request)
                    } else {
                        self.page.failure = "Pause couldn’t load the first X page. WebKit error \(failure.code)."
                    }
                }
                return
            }
            if page.inboxOnly && interrupted { return }
            if cancelled { return }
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

import ActivityKit
import UserNotifications

enum Rescue {
    static let id = "pause.instagram.rescue"
    static func stop() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        for activity in Activity<RescueAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
    static func start() async throws {
        await stop()
        let start = Date()
        let deadline = start.addingTimeInterval(300)
        let center = UNUserNotificationCenter.current()
        let message = UNMutableNotificationContent()
        message.title = "🛟 Pull me out"
        message.body = "Five minutes on Instagram. Tap to return to Pause."
        message.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 300, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: message, trigger: trigger)
        let status = await center.notificationSettings().authorizationStatus
        let canNotify = status == .authorized || status == .provisional
        if canNotify { try await center.add(request) }
        let state = RescueAttributes.ContentState(start: start, deadline: deadline)
        do {
            _ = try Activity.request(attributes: RescueAttributes(session: UUID()),
                content: ActivityContent(state: state, staleDate: deadline), pushType: nil)
        } catch {
            if !canNotify { throw error }
        }
    }
    @MainActor static func exit() {
        PauseRouter.shared.path = []
        NotificationCenter.default.post(name: .init(id), object: nil)
        Task { await stop() }
    }
}

struct StartInstagramRescue: LiveActivityIntent {
    static var title: LocalizedStringResource = "Start Instagram Lifeline"
    static var openAppWhenRun: Bool = false
    func perform() async throws -> some IntentResult {
        try await Rescue.start()
        return .result()
    }
}
struct StopInstagramRescue: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Instagram Lifeline"
    static var openAppWhenRun: Bool = false
    func perform() async throws -> some IntentResult {
        await Rescue.stop()
        return .result()
    }
}
final class RescueDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            if response.notification.request.identifier == Rescue.id { Rescue.exit() }
            completionHandler()
        }
    }
}

private struct SafariPost: Codable, Identifiable {
    let path: String
    let text: String
    var id: String { String(path.split(separator: "/").last ?? "") }
    var author: String { String(path.split(separator: "/").first ?? "") }
    var url: URL { URL(string: "https://x.com/" + path)! }
    static func valid(_ rows: [Self]) -> Bool {
        (1...8).contains(rows.count) && rows.allSatisfy {
            $0.path.range(of: #"\A[A-Za-z0-9_]{1,15}/status/[0-9]{1,20}\z"#, options: .regularExpression) != nil && $0.text.utf8.count <= 2000
        }
    }
    var topic: String {
        let words = (author + " " + text).lowercased()
        if ["milkmochabear","cute_sfw_memes","relationmemes","freakcuddles","monster high"].contains(where: { words.contains($0) }) { return "Her 💗" }
        if ["animation","editor","animatic","vfx","filmmaking","leac_official","inkbenart","glitch_prod","meditatecolor","behind_pics"].contains(where: { words.contains($0) }) { return "Studio" }
        if ["deadlock","deltarune","tobyfox","undertale","valvesoftware","fnaf","pokemon"].contains(where: { words.contains($0) }) { return "Games" }
        return "Following"
    }
}

private struct SafariInbox: View {
    @Binding var pending: [SafariPost]
    @AppStorage("safari.batch.v1") private var data = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    private var saved: [SafariPost] {
        (try? JSONDecoder().decode([SafariPost].self, from: data)) ?? []
    }
    private func store(_ rows: [SafariPost]) {
        if let encoded = try? JSONEncoder().encode(rows) { data = encoded }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    PasteButton(payloadType: String.self) { strings in
                        guard let raw = strings.first, raw.utf8.count < 40000,
                              let rows = try? JSONDecoder().decode([SafariPost].self, from: Data(raw.utf8)),
                              SafariPost.valid(rows) else {
                            message = "Choose Copy with captions in Pause for X first."
                            return
                        }
                        pending = rows
                        message = ""
                    }
                    if !message.isEmpty { Text(message).font(.caption) }
                } footer: {
                    Text("In Safari open x.com → Page Menu → Pause for X. Select posts and open links or copy captions. Saves stay in Pause until removed.")
                }
                if !pending.isEmpty {
                    Section("Review before saving") {
                        ForEach(pending.indices, id: \.self) { i in
                            let row = pending[i]
                            VStack(alignment: .leading) {
                                Text(verbatim: row.path).bold()
                                Text(verbatim: row.text)
                            }
                        }
                        Button("Save to Pause") {
                            var rows = saved
                            for item in pending.reversed() {
                                let existing = rows.first { $0.id == item.id }
                                rows.removeAll { $0.id == item.id }
                                rows.insert(item.text.isEmpty ? (existing ?? item) : item, at: 0)
                            }
                            store(rows)
                            pending = []
                            message = "Saved"
                        }
                        Button("Discard", role: .cancel) { pending = [] }
                    }
                }
                ForEach(["Her 💗", "Studio", "Games", "Following"], id: \.self) { group in
                    let items = saved.filter { $0.topic == group }
                    if !items.isEmpty {
                        Section(group) {
                            ForEach(items) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(verbatim: "@" + item.author).bold()
                                    if !item.text.isEmpty { Text(verbatim: item.text) }
                                    HStack {
                                        Link("View on X ↗", destination: item.url)
                                        Spacer()
                                        ShareLink(item: item.url)
                                    }.buttonStyle(.borderless)
                                }.swipeActions {
                                    Button("Remove", role: .destructive) { store(saved.filter { $0.id != item.id }) }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("From Safari")
            .toolbar { Button("Done") { dismiss() } }
        }.tint(.yellow).preferredColorScheme(.dark)
    }
}
