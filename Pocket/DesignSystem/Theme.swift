import SwiftUI
import PocketCore

/// Tasarım sisteminin renk tokenları. View'larda ham hex yok, sadece `Theme.xxx`.
/// Her renk açık/koyu çift olarak tanımlıdır; sistem teması değişince otomatik geçer.
enum Theme {
    // Açık mod: pastel set (sis mavisi, adaçayı, limon, antrasit, inci beyazı) + lacivert vurgu.
    // Gece modu: lacivert zemin, krem metin, adaçayı vurgu.
    static let background = Color(light: 0xF7F7FA, dark: 0x1A2140)
    static let surface = Color(light: 0xFFFFFF, dark: 0x242C52)
    static let surfaceRaised = Color(light: 0xEEF1F6, dark: 0x2A3358)
    static let line = Color(light: 0xE3E7EE, dark: 0x2E3760)
    static let textPrimary = Color(light: 0x202124, dark: 0xEFE6D3)
    static let textSecondary = Color(light: 0x6E7686, dark: 0xB4A98F)

    // Vurgu: açıkta lacivert (halka, seçili sekme), gecede adaçayı
    static let accent = Color(light: 0x3B4A7A, dark: 0xB4BE7A)
    static let accentDeep = Color(light: 0x24305E, dark: 0xC9D49A)
    static let accentSoft = Color(light: 0xDDE6F0, dark: 0x343D3A)
    /// Birincil buton: açıkta limon zemin + antrasit yazı (referans tasarım), gecede adaçayı + lacivert.
    static let accentButton = Color(light: 0xF1F6B8, dark: 0xB4BE7A)
    static let onAccentButton = Color(light: 0x202124, dark: 0x1A2140)
    /// Yuvarlak "−" butonu: açıkta antrasit daire, üstünde limon işaret.
    static let fab = Color(light: 0x202124, dark: 0xB4BE7A)
    static let onFab = Color(light: 0xF1F6B8, dark: 0x1A2140)

    // Semantik
    static let warning = Color(light: 0x8A6A14, dark: 0xC9A77A)
    static let warningSoft = Color(light: 0xFBF3C9, dark: 0x3E3426)
    static let danger = Color(light: 0xB23A48, dark: 0xE0A4A8)
    static let dangerSoft = Color(light: 0xF8DDE0, dark: 0x4A2F36)

    /// Kategori renk çifti: chip zemini (`fill`) ve üzerindeki yazı/ikon (`ink`).
    struct CategoryColors {
        let fill: Color
        let ink: Color
    }

    static func colors(for token: CategoryColorToken) -> CategoryColors {
        switch token {
        case .mauve: CategoryColors(fill: Color(light: 0xEEDDE3, dark: 0x4A3238), ink: Color(light: 0x7A4A5C, dark: 0xE3B4B8))
        case .blossom: CategoryColors(fill: Color(light: 0xF8DEDC, dark: 0x4A2F36), ink: Color(light: 0x9A4650, dark: 0xF0C3C6))
        case .pastelBlue: CategoryColors(fill: Color(light: 0xDDE6F0, dark: 0x27395A), ink: Color(light: 0x2F4F7A, dark: 0xBBD6EC))
        case .wedgewood: CategoryColors(fill: Color(light: 0xD8E0EC, dark: 0x2B3D55), ink: Color(light: 0x3B5673, dark: 0xB6CCE0))
        case .pond: CategoryColors(fill: Color(light: 0xD8E6D2, dark: 0x24403A), ink: Color(light: 0x3E6B4A, dark: 0xA8D4C2))
        case .caramel: CategoryColors(fill: Color(light: 0xF1F6B8, dark: 0x4A3F2A), ink: Color(light: 0x6B6A1A, dark: 0xE8CF92))
        case .terracotta: CategoryColors(fill: Color(light: 0xF8E1D5, dark: 0x4C3028), ink: Color(light: 0x9A4E2E, dark: 0xF0B59C))
        case .cognac: CategoryColors(fill: Color(light: 0xEADFD0, dark: 0x46362A), ink: Color(light: 0x6A4A28, dark: 0xD9B88F))
        case .oxblood: CategoryColors(fill: Color(light: 0xEBD6DA, dark: 0x4B2A31), ink: Color(light: 0x7A3443, dark: 0xE3A9B2))
        case .burgundy: CategoryColors(fill: Color(light: 0xE6DCDC, dark: 0x3F3133), ink: Color(light: 0x4E3A3A, dark: 0xD7B9B5))
        case .classicBlue: CategoryColors(fill: Color(light: 0xD6DCEC, dark: 0x27335A), ink: Color(light: 0x24305E, dark: 0xB3C2E6))
        case .pinkLavender: CategoryColors(fill: Color(light: 0xECDFE8, dark: 0x46313C), ink: Color(light: 0x7A4E6E, dark: 0xE0B9CB))
        case .courtBlue: CategoryColors(fill: Color(light: 0xE0E2F3, dark: 0x30345C), ink: Color(light: 0x444B8C, dark: 0xBFC3EC))
        case .sage: CategoryColors(fill: Color(light: 0xD8E6D2, dark: 0x343D3A), ink: Color(light: 0x4A6B45, dark: 0xC9D49A))
        }
    }
}

extension Color {
    /// Açık ve koyu mod için iki hex alan kurucu. Sistem teması değişince UIKit otomatik seçer.
    ///
    /// NOT: `fileprivate` dışarıya kapalı; tema dışında kimse hex ile renk kuramasın diye.
    fileprivate init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
