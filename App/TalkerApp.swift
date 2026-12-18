import SwiftUI
import UIKit

@main
struct TalkerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var store = Store.shared
    @StateObject private var router = Router.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(router)
                .preferredColorScheme(.dark)
                .tint(Theme.ember)
                .onOpenURL { url in router.open(url) }
                .onChange(of: phase) { p in
                    if p != .active { store.saveNow() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Pref.register()
        Diag.setup()
        // From iOS 26 the system draws its own bars (floating glass over the black page, white titles in the dark
        // scheme); a custom bar appearance there leaves the large titles undrawn. Before that: solid black bars
        // for the OLED screen, so that content never shows through them.
        if #available(iOS 26.0, *) { return true }
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = .black
        tab.shadowColor = UIColor(white: 0.17, alpha: 1)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = .black
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        return true
    }
}

enum MainTab: String {
    case chats, topics, me
}

/// Which screen is up.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab: MainTab = .chats
    @Published var chatPath: [String] = []
    @Published var topicsPath: [String] = []
    @Published var showNewMatch = false
    /// Test hooks: scroll the screen in front to a named place, and open every "If she…" list.
    @Published var scrollTarget: String?
    @Published var expandAll = false

    /// The match "Restart a chat" should start with, when it was opened from a chat.
    @Published var situationMatch: String?
    /// The situation whose answer is on screen in "Restart a chat".
    @Published var situationShown: String?
    /// Which side of Situations is up: "situation" (restart a chat) or "flow" (script a call or a date).
    @Published var situationMode = CoachTask.situation.rawValue
    /// The situation whose flow is shown as cue cards, full screen.
    @Published var cueCards: String?
    /// Test hook: the cue card to turn to.
    @Published var cuePage: Int?
    static let situations = "situations"

    /// Opens "Restart a chat", on top of the chat it was asked from.
    func openSituations(for matchID: String? = nil, mode: CoachTask? = nil) {
        if let mode = mode { situationMode = mode.rawValue }
        situationMatch = matchID
        showNewMatch = false
        tab = .chats
        if chatPath.last != Self.situations { chatPath.append(Self.situations) }
    }

    func openMatch(_ id: String) {
        showNewMatch = false
        tab = .chats
        chatPath = [id]
    }

    func open(_ url: URL) {
        guard url.scheme == "talker" else { return }
        if url.host == "_diag" { Diag.handle(url); return }
        switch url.host ?? "" {
        case "topics": tab = .topics
        case "me": tab = .me
        case "new": tab = .chats; showNewMatch = true
        case "restart": openSituations(mode: .situation)
        case "flow": openSituations(mode: .flow)
        default: tab = .chats
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    var body: some View {
        TabView(selection: $router.tab) {
            ChatsView()
                .tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right.fill") }
                .tag(MainTab.chats)
            TopicsView()
                .tabItem { Label("Topics", systemImage: "sparkles") }
                .tag(MainTab.topics)
            MeView()
                .tabItem { Label("Me", systemImage: "person.crop.circle.fill") }
                .tag(MainTab.me)
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 132)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.toast)
        .task(id: store.toast?.id) {
            guard store.toast != nil else { return }
            do {
                try await Task.sleep(nanoseconds: 2_800_000_000)
                store.toast = nil
            } catch {}
        }
    }
}
