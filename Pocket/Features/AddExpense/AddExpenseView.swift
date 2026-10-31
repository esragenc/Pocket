import SwiftUI
import PocketCore

/// Sheet'e hangi değerlerle açılacağını taşır: widget, şablon ve "Yeni şablon" buradan gelir.
///
/// NOT: `Identifiable` olması `.sheet(item:)` ile kullanılmasını sağlar. `.sheet(isPresented:)`
/// içeriği bazen eski state ile kurar (prefill nil kalır); `item` tabanlı sheet her istekte taze kurulur.
struct AddExpensePrefill: Identifiable {
    var id = UUID()
    var amount: Money?
    var categoryID: SpendingCategory.ID?
    var saveAsTemplate = false
}

/// Harcama girişi: tutar → kategori → kaydet. Zorunlu adım sadece bu ikisi.
struct AddExpenseView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var amountText: String
    @State private var selectedCategoryID: SpendingCategory.ID?
    @State private var note = ""
    @State private var saveAsTemplate: Bool
    @State private var showsNote = false
    /// Şablon ve taksit seçenekleri; nadir kullanılır, "⋯" ile açılır.
    @State private var showsMore: Bool
    @State private var paidBy: Expense.Payer = .me
    @State private var isShared = true
    @State private var installments = 1
    @State private var entryCurrency: String = ""
    /// Son kullanılan giriş birimi; harcamalar hep sterlinle yapılıyorsa her açılışta ₺'den £'a geçmek gerekmez.
    /// NOT: `@AppStorage` UserDefaults'a bağlı @State; bütçe verisi değil, arayüz tercihi olduğu için profile girmez.
    @AppStorage("lastExpenseCurrency") private var lastExpenseCurrency = ""
    /// Kartla ödendiyse kart; varsayılan nakit/hesap. Tek dokunuşla değişir.
    @State private var chargedToDebtID: Debt.ID?

    init(prefill: AddExpensePrefill? = nil) {
        // NOT: @State'e ilk değer `_amountText = State(initialValue:)` ile verilir; dışarıdan
        // gelen prefill sadece ilk açılışta kullanılır, sonrası view'ın kendi durumudur.
        _amountText = State(initialValue: prefill?.amount.map { $0.inputText() } ?? "")
        _selectedCategoryID = State(initialValue: prefill?.categoryID)
        _saveAsTemplate = State(initialValue: prefill?.saveAsTemplate ?? false)
        _showsMore = State(initialValue: prefill?.saveAsTemplate ?? false)
    }

    /// Girilen tutar, girildiği para biriminde.
    private var enteredAmount: Money? { MoneyParser.parse(amountText) }
    private var effectiveCurrency: String { entryCurrency.isEmpty ? appState.currencyCode : entryCurrency }
    private var isForeign: Bool { effectiveCurrency != appState.currencyCode }
    /// Ana para birimine çevrilmiş tutar; bütçeye bu düşer.
    private var amount: Money? { enteredAmount.map { appState.converter.toBase($0, from: effectiveCurrency) } }
    private var canSave: Bool { (amount?.kurus ?? 0) > 0 && selectedCategoryID != nil }
    /// Ana birim + kuru bilinen yabancı birimler. Kuru olmayan birimle giriş yapılamaz; 1:1 sayılırdı.
    private var selectableCurrencies: [String] {
        [appState.currencyCode] + Currency.supported.filter { $0 != appState.currencyCode && appState.converter.rate(for: $0) != nil }
    }
    private var installmentAmount: Money {
        guard let amount, installments > 1 else { return .zero }
        return Money(kurus: Int((Double(amount.kurus) / Double(installments)).rounded(.up)))
    }

    var body: some View {
        VStack(spacing: Spacing.l) {
            Capsule().fill(Theme.line).frame(width: 40, height: 5).padding(.top, Spacing.s)

            amountDisplay

            if appState.converter.hasForeignRates {
                HStack(spacing: Spacing.s) {
                    CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { entryCurrency = $0; lastExpenseCurrency = $0 }), codes: selectableCurrencies)
                        .frame(maxWidth: 220)
                    if isForeign, let amount {
                        Text("= \(amount.formatted(currencyCode: appState.currencyCode))").font(Typography.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
                            .contentTransition(.numericText())
                    }
                }
            }

            categoryPicker

            if !appState.creditCards.isEmpty, !saveAsTemplate {
                cardChips
            }

            if let category = selectedCategoryID.flatMap(appState.category(for:)), category.sharing != nil, !saveAsTemplate {
                PayerChip(paidBy: $paidBy, isShared: $isShared, myPercent: category.sharing?.myPercent ?? 50)
                    .transition(.scale.combined(with: .opacity))
            }

            if showsNote || saveAsTemplate {
                TextField(saveAsTemplate ? "Şablon adı, örn. Kahve" : "Not (isteğe bağlı)", text: $note)
                    .font(Typography.body)
                    .padding(Spacing.m)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            NumpadView(text: $amountText)

            HStack(spacing: Spacing.s) {
                Button {
                    withAnimation(.snappy) { showsNote.toggle() }
                } label: {
                    Image(systemName: showsNote ? "text.alignleft" : "text.badge.plus")
                        .frame(width: 56, height: 56)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)

                Button {
                    save()
                } label: {
                    Text(saveAsTemplate ? "Şablonu kaydet" : (installments > 1 ? "Taksitle kaydet" : "Kaydet"))
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.5)

                Button {
                    withAnimation(.snappy) { showsMore.toggle() }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 56, height: 56)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        .foregroundStyle(showsMore ? Theme.accentDeep : Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Diğer seçenekler"))
            }

            if showsMore {
                HStack {
                    Toggle(isOn: $saveAsTemplate.animation(.snappy)) {
                        Text("Hızlı şablon olarak da kaydet").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                    }
                    .tint(Theme.accent)
                    .disabled(installments > 1)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if showsMore, !saveAsTemplate {
                // NOT: Taksit 1 ise normal harcama; 2+ ise harcama yerine faizsiz borç kaydı açılır ve her ay taksit düşer.
                Stepper(value: $installments, in: 1...24) {
                    HStack {
                        Image(systemName: "calendar.badge.clock").foregroundStyle(Theme.textSecondary)
                        Text(installments == 1 ? "Tek çekim" : "\(installments) taksit · ayda \(installmentAmount.formatted(currencyCode: appState.currencyCode))")
                            .font(Typography.caption).foregroundStyle(installments == 1 ? Theme.textSecondary : Theme.textPrimary)
                    }
                }
                .font(Typography.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.l)
        // NOT: Sheet'in kendi zemini `presentationBackground` ile boyanır; `.background` sadece içeriği kaplar.
        .presentationBackground(Theme.background)
        .presentationDetents([.large])
        .onAppear {
            // Hatırlanan birim yalnızca kuru hâlâ biliniyorsa uygulanır; yoksa ana birimde kalır.
            if entryCurrency.isEmpty, selectableCurrencies.contains(lastExpenseCurrency) { entryCurrency = lastExpenseCurrency }
        }
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Radius.sheet)
    }

    private var amountDisplay: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text("−").font(Typography.amountEntry).foregroundStyle(Theme.textSecondary)
            Text(amountText.isEmpty ? "0" : MoneyInputFormatter.format(amountText))
                .font(Typography.amountEntry)
                .monospacedDigit()
                .foregroundStyle(amountText.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: amountText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(Currency.symbol(for: effectiveCurrency)).font(Typography.title).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.m)
    }

    /// Kart seçimi: seçili kart vurgulu, tekrar dokununca nakde döner.
    private var cardChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                Image(systemName: "creditcard").font(.caption).foregroundStyle(Theme.textSecondary)
                ForEach(appState.creditCards) { card in
                    let isSelected = chargedToDebtID == card.id
                    Button {
                        withAnimation(.snappy) { chargedToDebtID = isSelected ? nil : card.id }
                    } label: {
                        CategoryChip(title: card.institution, symbol: isSelected ? "checkmark" : nil,
                                     colors: isSelected ? Theme.colors(for: .oxblood) : Theme.CategoryColors(fill: Theme.surfaceRaised, ink: Theme.textSecondary))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                ForEach(appState.categories.sorted { $0.sortOrder < $1.sortOrder }) { category in
                    Button {
                        withAnimation(.snappy) { selectedCategoryID = category.id }
                    } label: {
                        CategoryChip(
                            title: category.name,
                            symbol: category.symbol,
                            colors: Theme.colors(for: category.colorToken),
                            isSelected: selectedCategoryID == category.id
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spacing.xs)
        }
        .sensoryFeedback(.selection, trigger: selectedCategoryID)
    }

    private func save() {
        guard let amount, let categoryID = selectedCategoryID else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespaces)
        Task {
            if saveAsTemplate {
                let title = trimmedNote.isEmpty ? (appState.category(for: categoryID)?.name ?? "") : trimmedNote
                await appState.addTemplate(title: title, amount: amount, categoryID: categoryID)
            } else if installments > 1 {
                let title = trimmedNote.isEmpty ? (appState.category(for: categoryID)?.name ?? "Taksit") : trimmedNote
                await appState.addInstallment(title: title, total: amount, count: installments)
            } else {
                let category = appState.category(for: categoryID)
                await appState.add(Expense(
                    amount: amount,
                    categoryID: categoryID,
                    note: trimmedNote.isEmpty ? nil : trimmedNote,
                    paidBy: category?.sharing == nil ? .me : paidBy,
                    isShared: category?.sharing == nil ? nil : (isShared ? nil : false),
                    originalAmount: isForeign ? enteredAmount : nil,
                    originalCurrency: isForeign ? effectiveCurrency : nil,
                    chargedToDebtID: chargedToDebtID
                ))
            }
            dismiss()
        }
    }
}

/// Ortak kategoride "Ben aldım / O aldı / Bölüşme yok" seçimi. Dokun ya da kaydır; varsayılan ben aldım.
///
/// NOT: Üç durum tek satırda; `DragGesture` ile sağa/sola kaydırmak seçimi ilerletir, haptic eşlik eder.
struct PayerChip: View {
    @Binding var paidBy: Expense.Payer
    @Binding var isShared: Bool
    var myPercent: Int

    private enum Choice: CaseIterable { case me, other, solo }

    private var choice: Choice {
        if !isShared { return .solo }
        return paidBy == .me ? .me : .other
    }

    private func apply(_ choice: Choice) {
        withAnimation(.snappy(duration: 0.2)) {
            switch choice {
            case .me: isShared = true; paidBy = .me
            case .other: isShared = true; paidBy = .other
            case .solo: isShared = false; paidBy = .me
            }
        }
    }

    private func step(_ delta: Int) {
        let all = Choice.allCases
        guard let index = all.firstIndex(of: choice) else { return }
        apply(all[(index + delta + all.count) % all.count])
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            option(.me, title: "Ben aldım", symbol: "person.fill")
            option(.other, title: "O aldı", symbol: "person.2.fill")
            option(.solo, title: "Bölüşme yok", symbol: "person.slash")
        }
        .padding(Spacing.xs)
        .background(Theme.surfaceRaised, in: Capsule())
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                step(value.translation.width > 0 ? 1 : -1)
            }
        )
        .sensoryFeedback(.selection, trigger: choice)
        .overlay(alignment: .bottom) {
            Text(choice == .solo ? "Tamamı benden" : "Benim payım %\(myPercent)")
                .font(Typography.label).foregroundStyle(Theme.textSecondary)
                .offset(y: 20)
        }
        .padding(.bottom, Spacing.l)
    }

    private func option(_ value: Choice, title: LocalizedStringKey, symbol: String) -> some View {
        let selected = value == choice
        return Button { apply(value) } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol).font(.caption.weight(.semibold))
                Text(title).font(Typography.caption)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(selected ? Theme.accentDeep : Color.clear, in: Capsule())
            .foregroundStyle(selected ? Theme.onAccentButton : Theme.textSecondary)
        }
        .buttonStyle(.plain)
    }
}

/// 3×4 tuş takımı: 1-9, ondalık ayırıcı, 0, sil. Metni düzenler, parse işi `MoneyParser`'da.
/// Ondalık tuşu cihaz diline uyar (Türkçe ",", İngilizce "."); metni biçimleyen ve okuyan taraf da aynı kuralı kullanır.
struct NumpadView: View {
    @Binding var text: String

    private let decimal = Locale.current.decimalSeparator ?? ","
    private var keys: [[String]] { [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [decimal, "0", "⌫"]] }

    var body: some View {
        VStack(spacing: Spacing.s) {
            ForEach(keys, id: \.self) { row in
                HStack(spacing: Spacing.s) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            press(key)
                        } label: {
                            Text(key)
                                .font(Typography.key)
                                .frame(maxWidth: .infinity)
                                .frame(height: 60)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .buttonStyle(NumpadKeyStyle())
                    }
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: text)
    }

    private func press(_ key: String) {
        switch key {
        case "⌫":
            if !text.isEmpty { text.removeLast() }
        case decimal:
            if !text.contains(decimal) { text += text.isEmpty ? "0" + decimal : decimal }
        default:
            // En fazla iki ondalık basamak, başta gereksiz sıfır yok.
            if let separator = text.range(of: decimal), text.distance(from: separator.upperBound, to: text.endIndex) >= 2 { return }
            if text == "0" { text = key } else { text += key }
        }
    }
}

private struct NumpadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

#Preview {
    AddExpenseView()
        .environment(PreviewData.populatedState())
}
