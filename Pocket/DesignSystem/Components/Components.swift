import SwiftUI
import PocketCore

/// Para tutarı gösterimi. Tutar değişince rakamlar sayarak geçer, tabular basamak.
struct AmountText: View {
    var amount: Money
    var currencyCode: String
    var font: Font = Typography.hero
    var color: Color = Theme.textPrimary

    var body: some View {
        Text(amount.formatted(currencyCode: currencyCode))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            // NOT: `.numericText()` sayı değişince basamakları yukarı/aşağı kaydırarak geçirir.
            // Dışarıda `withAnimation { ... }` içinde değer değiştiğinde çalışır.
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Kategori veya şablon chip'i. `fill` zemin, `ink` yazı; seçili olunca ink zemin olur.
struct CategoryChip: View {
    var title: String
    var symbol: String?
    var colors: Theme.CategoryColors
    var isSelected = false

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if let symbol {
                Image(systemName: symbol).font(.caption.weight(.semibold))
            }
            Text(title).font(Typography.caption)
        }
        .lineLimit(1)
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(isSelected ? colors.ink : colors.fill, in: Capsule())
        .foregroundStyle(isSelected ? colors.fill : colors.ink)
        .scaleEffect(isSelected ? 1.04 : 1)
        .animation(.snappy(duration: 0.2), value: isSelected)
    }
}

/// Kart zemini: tek bir yerde tanımlı, her yerde aynı köşe ve dolgu.
struct Card<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(Spacing.l)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }
}

/// Birincil buton: tam genişlik, vurgu rengi.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.l)
            .background(Theme.accentButton, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .foregroundStyle(Theme.onAccentButton)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Alt ortadaki yuvarlak harcama butonu. İşaret "−": para cepten çıkıyor.
struct FloatingActionButton: View {
    var action: () -> Void
    /// Tek yerden değiştirilebilsin diye sabit. "plus" yaparsan tüm uygulama değişir.
    static let symbol = "minus"

    var body: some View {
        Button(action: action) {
            Image(systemName: Self.symbol)
                .font(.system(size: 26, weight: .bold))
                .frame(width: 64, height: 64)
                .background(Theme.fab, in: Circle())
                .foregroundStyle(Theme.onFab)
                .shadow(color: Theme.textPrimary.opacity(0.18), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Harcama ekle"))
    }
}

/// Küçük başlık + değer çifti; ay özeti satırındaki üç kutu için.
struct StatTile: View {
    var title: LocalizedStringKey
    var value: String
    var tint: Color = Theme.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            Text(value).font(Typography.headline).monospacedDigit().foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
    }
}

/// Form satırlarını temaya boyar. Her Form'da aynı üç satırı tekrar etmemek için tek modifier.
///
/// NOT: `environment(\.defaultMinListRowHeight)` gibi ortam değerleri ve `listRowBackground`
/// alt ağaçtaki tüm satırlara uygulanır; Form'un kendisine vermek yeterlidir.
struct ThemedFormRows: ViewModifier {
    func body(content: Content) -> some View {
        content
            .tint(Theme.accent)
            .foregroundStyle(Theme.textPrimary)
            .listRowBackground(Theme.surface)
    }
}

extension View {
    func themedFormRows() -> some View { modifier(ThemedFormRows()) }
}
