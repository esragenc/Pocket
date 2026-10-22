import SwiftUI

/// Alt sekmeler: Bugün (harcama girişi), Bu ay (plan, zarflar, geçmiş), Ödemeler, Borçlar, Profil.
///
/// NOT: `TabView` + `.tabItem` sistemin kendi sekme çubuğu; erişilebilirlik ve kaydırma davranışı bedava.
/// Sekme kimliği için `enum Tab` kullanmak, string karşılaştırmasından güvenli.
struct MainTabView: View {
    enum Tab: Hashable { case today, month, payments, debts, profile }

    @State private var selection: Tab = .today

    init() {
        // NOT: SwiftUI sekme çubuğunun zeminini doğrudan boyayamaz; UIKit görünümü üzerinden tema uygulanır.
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Theme.surface)
        appearance.shadowColor = UIColor(Theme.line)
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("Bugün", systemImage: "circle.circle.fill") }
                .tag(Tab.today)
            MonthView()
                .tabItem { Label("Bu ay", systemImage: "chart.pie.fill") }
                .tag(Tab.month)
            PaymentsView()
                .tabItem { Label("Ödemeler", systemImage: "calendar.badge.clock") }
                .tag(Tab.payments)
            DebtsView()
                .tabItem { Label("Borçlar", systemImage: "creditcard.fill") }
                .tag(Tab.debts)
            ProfileView()
                .tabItem { Label("Profil", systemImage: "person.crop.circle") }
                .tag(Tab.profile)
        }
        .tint(Theme.accentDeep)
    }
}

#Preview {
    MainTabView().environment(PreviewData.populatedState()).environment(PreviewData.lock)
}
