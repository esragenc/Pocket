import SwiftUI
import PocketCore

// NOT: `@main` uygulamanın giriş noktası; React Native'deki `AppRegistry.registerComponent`.
// `App` protokolü tek bir `body` ister, içinde pencereler (`WindowGroup`) tanımlanır.
@main
struct PocketApp: App {
    // NOT: `@State` burada AppState'in sahibi. @Observable bir sınıfı @State ile tutmak,
    // onun ömrünü bu view'a bağlar; uygulama yaşadığı sürece tek bir AppState olur.
    @State private var appState = AppState(repository: AppEnvironment.makeRepository(), notifications: LocalNotificationScheduler(), rateProvider: FrankfurterRateProvider())
    @State private var appLock = AppLock()

    var body: some Scene {
        WindowGroup {
            RootView()
                // NOT: `.environment(...)` değeri alt ağacın tamamına dağıtır; React Context'in karşılığı.
                // Alt view'lar `@Environment(AppState.self)` ile okur, prop zinciri kurmaya gerek kalmaz.
                .environment(appState)
                .environment(appLock)
                .tint(Theme.accent)
        }
    }
}

/// Uygulamanın gerçek bağımlılıklarını kurar. Önizleme ve testler bunun yerine InMemoryRepository verir.
enum AppEnvironment {
    static func makeRepository() -> any PocketRepository {
        SharedStorage.migrateLegacyDataIfNeeded()
        return SharedStorage.makeRepository()
    }
}

/// Açılışta hangi ekranın görüneceğine karar verir: yükleniyor, ilk kurulum ya da ana ekran.
struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(AppLock.self) private var appLock
    @Environment(\.scenePhase) private var scenePhase
    /// Soğuk açılışta bir kez oynayan marka animasyonu; bitince kaybolur.
    @State private var isLaunching = true

    var body: some View {
        content
            .overlay {
                if appLock.isLocked && appState.phase == .ready {
                    LockScreenOverlay(lock: appLock).transition(.opacity)
                }
            }
            .overlay {
                if isLaunching {
                    LaunchAnimationView { isLaunching = false }
                        .transition(.opacity)
                }
            }
            .animation(.snappy, value: appLock.isLocked)
            .animation(.easeOut(duration: 0.35), value: isLaunching)
    }

    private var content: some View {
        Group {
            switch appState.phase {
            case .loading:
                ProgressView()
            case .onboarding:
                OnboardingView()
            case .ready:
                MainTabView()
            case .failed(let message):
                ContentUnavailableView("Veri açılamadı", systemImage: "exclamationmark.triangle", description: Text(message))
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // NOT: `.task` view ekrana gelince bir kez async iş başlatır, view kaybolunca iptal eder.
        // React'teki `useEffect(() => { ... }, [])` + AbortController birleşimi gibi.
        .task { await appState.load() }
        // NOT: `onOpenURL` widget ve kısayollardan gelen deep link'i yakalar: pocket://add?category=...
        .onOpenURL { url in
            guard let link = DeepLink.parse(url) else { return }
            appState.requestAddExpense(AddExpensePrefill(amount: link.amount, categoryID: link.categoryID))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { appLock.didEnterBackground() }
            guard phase == .active else { return }
            appLock.didBecomeActive()
            Task {
                await appState.reloadFromDisk()
                await appState.refreshExchangeRatesIfStale()
            }
            if LaunchRequest.consumeAdd() { appState.requestAddExpense(AddExpensePrefill()) }
        }
    }
}
