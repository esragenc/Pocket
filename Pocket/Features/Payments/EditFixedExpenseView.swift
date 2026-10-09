import SwiftUI
import PocketCore

/// Sabit gider ekleme ve düzenleme formu. `expense` nil ise yeni kayıt.
///
/// NOT: `Form` sistemin ayar ekranı görünümü; satırlar, bölümler ve klavye davranışı hazır gelir.
/// `scrollContentBackground(.hidden)` ile kendi zemin rengimizi koyarız.
struct EditFixedExpenseView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: FixedExpense?
    @State private var name: String
    @State private var amountText: String
    @State private var dueDay: Int
    @State private var isYearly: Bool
    @State private var yearlyMonth: Int
    @State private var isSubscription: Bool
    @State private var isActive: Bool
    @State private var currencyCode: String
    @State private var confirmDelete = false

    init(expense: FixedExpense?) {
        existing = expense
        _currencyCode = State(initialValue: expense?.currencyCode ?? "")
        _name = State(initialValue: expense?.name ?? "")
        _amountText = State(initialValue: expense.map { $0.amount.formattedPlain() } ?? "")
        _dueDay = State(initialValue: expense?.dueDay ?? 1)
        _isSubscription = State(initialValue: expense?.isSubscription ?? false)
        _isActive = State(initialValue: expense?.isActive ?? true)
        if case .yearly(let month) = expense?.recurrence {
            _isYearly = State(initialValue: true)
            _yearlyMonth = State(initialValue: month)
        } else {
            _isYearly = State(initialValue: false)
            _yearlyMonth = State(initialValue: Calendar.current.component(.month, from: .now))
        }
    }

    private var amount: Money? { MoneyParser.parse(amountText) }
    private var effectiveCurrency: String { currencyCode.isEmpty ? appState.currencyCode : currencyCode }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (amount?.kurus ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ad, örn. Kira", text: $name)
                    MoneyField(text: $amountText, placeholder: "0", symbol: Currency.symbol(for: effectiveCurrency))
                        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { currencyCode = $0 == appState.currencyCode ? "" : $0 }))
                }
                Section("Vade") {
                    Picker("Ayın günü", selection: $dueDay) {
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Toggle("Yılda bir", isOn: $isYearly)
                    if isYearly {
                        Picker("Ay", selection: $yearlyMonth) {
                            ForEach(1...12, id: \.self) { month in
                                Text(Calendar.current.monthSymbols[month - 1]).tag(month)
                            }
                        }
                    }
                }
                Section {
                    Toggle("Abonelik", isOn: $isSubscription)
                    Toggle("Aktif", isOn: $isActive)
                } footer: {
                    Text("Abonelikler ayrıca yıllık toplam olarak gösterilir. Pasif giderler bütçeye ve takvime girmez.")
                }
                if existing != nil {
                    Section {
                        Button("Sil", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Sabit gider" : "Düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(!canSave) }
            }
            .confirmationDialog("Bu gider silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    guard let existing else { return }
                    Task { await appState.delete(fixedExpense: existing); dismiss() }
                }
            }
        }
    }

    private func save() {
        guard let amount else { return }
        let expense = FixedExpense(
            id: existing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            amount: amount,
            dueDay: dueDay,
            recurrence: isYearly ? .yearly(month: yearlyMonth) : .monthly,
            isSubscription: isSubscription,
            isActive: isActive,
            currencyCode: currencyCode.isEmpty ? nil : currencyCode
        )
        Task { await appState.upsert(fixedExpense: expense); dismiss() }
    }
}

/// Gelir kaynağı formu; aynı kalıp, daha kısa.
struct EditIncomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: IncomeSource?
    @State private var name: String
    @State private var amountText: String
    @State private var currencyCode: String

    init(income: IncomeSource?) {
        existing = income
        _name = State(initialValue: income?.name ?? "")
        _amountText = State(initialValue: income.map { $0.amount.formattedPlain() } ?? "")
        _currencyCode = State(initialValue: income?.currencyCode ?? "")
    }

    private var amount: Money? { MoneyParser.parse(amountText) }
    private var effectiveCurrency: String { currencyCode.isEmpty ? appState.currencyCode : currencyCode }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (amount?.kurus ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ad, örn. Maaş", text: $name)
                    MoneyField(text: $amountText, placeholder: "0", symbol: Currency.symbol(for: effectiveCurrency))
                        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { currencyCode = $0 == appState.currencyCode ? "" : $0 }))
                }
                if let existing {
                    Section {
                        Button("Sil", role: .destructive) {
                            Task { await appState.delete(income: existing); dismiss() }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Gelir" : "Düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        guard let amount else { return }
                        let income = IncomeSource(id: existing?.id ?? UUID(), name: name.trimmingCharacters(in: .whitespaces), amount: amount, currencyCode: currencyCode.isEmpty ? nil : currencyCode)
                        Task { await appState.upsert(income: income); dismiss() }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

#Preview {
    EditFixedExpenseView(expense: nil).environment(PreviewData.populatedState())
}
