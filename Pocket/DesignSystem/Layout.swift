import SwiftUI

/// Boşluk ölçeği. View'larda `padding(12)` gibi çıplak sayı yerine `Spacing.m`.
enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let chip: CGFloat = 999
    static let card: CGFloat = 18
    static let sheet: CGFloat = 28
    static let key: CGFloat = 14
}

/// Yazı rolleri. Büyük rakamlar yuvarlak hatlı (`.rounded`) ve eşit genişlikli basamaklı.
///
/// NOT: `Font` değerleri burada toplanınca ileride font değiştirmek tek dosya işi olur.
enum Typography {
    static let hero = Font.system(size: 44, weight: .bold, design: .rounded)
    static let amountEntry = Font.system(size: 56, weight: .bold, design: .rounded)
    static let title = Font.system(.title2, design: .rounded).weight(.bold)
    static let headline = Font.system(.headline, design: .rounded)
    static let body = Font.system(.body)
    static let callout = Font.system(.callout)
    static let caption = Font.system(.caption).weight(.medium)
    static let label = Font.system(.caption2).weight(.semibold)
    static let key = Font.system(size: 28, weight: .medium, design: .rounded)
}
