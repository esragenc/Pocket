import SwiftUI
import UIKit
import PocketCore

/// Para tutarı yazılan alan: her tuşta binlik ayırıcı eklenir ("90000" → "90.000"), imleç hep sonda kalır.
///
/// NOT: Bu, SwiftUI `TextField` yerine UIKit `UITextField` sarmalayan bir `UIViewRepresentable`.
/// Neden? SwiftUI'nin alanı metni dışarıdan değiştirince (biçimleme) imleci eski konumunda bırakıyor;
/// "90.000"i silip yeniden yazarken rakamlar ortaya giriyor, sıfırlar baştaki sıfır sanılıp yutuluyordu.
/// Tuşu UIKit'ten yakalayıp biçimli metni ve imleci kendimiz yazınca her tuş tam bir rakam ekler/siler.
/// React Native'deki native component wrap'ine benzer: `makeUIView` mount, `updateUIView` props güncellemesi,
/// `Coordinator` ise event handler'ların yaşadığı delegate nesnesi.
struct MoneyTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = .decimalPad
        field.font = Self.font
        field.adjustsFontForContentSizeCategory = true
        field.textColor = UIColor(Theme.textPrimary)
        field.tintColor = UIColor(Theme.accent)
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.text = MoneyInputFormatter.format(text)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        field.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(Theme.textSecondary).withAlphaComponent(0.6)])
        let formatted = MoneyInputFormatter.format(text)
        // Dışarıdan gelen değişiklik (ör. ödeme ekranının planı doldurması); yazarken ise metin zaten eşit.
        if field.text != formatted {
            field.text = formatted
            Self.moveCaretToEnd(field)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        private var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        /// Her tuşta çalışır. Değişikliği biz uygular, biçimler ve `false` döneriz; UIKit kendi eklemesini yapmaz.
        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            let current = field.text ?? ""
            guard let swiftRange = Range(range, in: current) else { return false }
            let formatted = MoneyInputFormatter.format(current.replacingCharacters(in: swiftRange, with: string))
            field.text = formatted
            MoneyTextField.moveCaretToEnd(field)
            text.wrappedValue = formatted
            return false
        }
    }

    private static func moveCaretToEnd(_ field: UITextField) {
        field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
    }

    /// `Typography.title` karşılığı: title2, yuvarlak tasarım, kalın, eş genişlikli rakamlar.
    private static var font: UIFont {
        let base = UIFont.preferredFont(forTextStyle: .title2)
        var descriptor = base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor
        descriptor = descriptor.withDesign(.rounded) ?? descriptor
        descriptor = descriptor.addingAttributes([
            .featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType, UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        ])
        return UIFont(descriptor: descriptor, size: 0)
    }
}
