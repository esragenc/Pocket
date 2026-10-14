import SwiftUI
import PocketCore

/// Borç ekleme ve düzenleme formu. Alanlar türe göre değişir.
struct EditDebtView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: Debt?
    @State private var institution: String
    @State private var kind: Debt.Kind
    @State private var remainingText: String
    @State private var limitText: String
    @State private var statementDay: Int
    @State private var dueDay: Int
    @State private var rateText: String
    @State private var paymentText: String
    @State private var installmentsText: String
    @State private var payoffChoice: PayoffChoice
    @State private var currencyCode: String
    @State private var confirmDelete = false
    /// Faiz alanına en son bizim yazdığımız değer; kullanıcı değiştirmediyse para birimiyle birlikte güncellenir.
    @State private var autoRateText: String?
    /// Yeni kayıt: bu ayın ödemesi zaten yapıldıysa takvimde ödendi görünür, girilen borç düşülmez.
    @State private var alreadyPaidThisMonth = false

    private enum PayoffChoice: Hashable { case minimum, fixed, full }

    init(debt: Debt?) {
        existing = debt
        _institution = State(initialValue: debt?.institution ?? "")
        _kind = State(initialValue: debt?.kind ?? .creditCard)
        _remainingText = State(initialValue: debt.map { $0.remaining.formattedPlain() } ?? "")
        _limitText = State(initialValue: debt?.limit.map { $0.formattedPlain() } ?? "")
        _statementDay = State(initialValue: debt?.statementDay ?? 14)
        _dueDay = State(initialValue: debt?.dueDay ?? 24)
        _rateText = State(initialValue: debt.map { Self.rateString($0.monthlyRatePercent) } ?? "")
        _installmentsText = State(initialValue: debt?.remainingInstallments.map(String.init) ?? "")
        _currencyCode = State(initialValue: debt?.currencyCode ?? "")
        switch debt?.cardPayoff {
        case .fixed(let amount):
            _payoffChoice = State(initialValue: .fixed)
            _paymentText = State(initialValue: amount.formattedPlain())
        case .full:
            _payoffChoice = State(initialValue: .full)
            _paymentText = State(initialValue: "")
        default:
            _payoffChoice = State(initialValue: .minimum)
            _paymentText = State(initialValue: debt.map { $0.monthlyPayment.isZero ? "" : $0.monthlyPayment.formattedPlain() } ?? "")
        }
    }

    private var remaining: Money? { MoneyParser.parse(remainingText) }
    private var linkedExpenses: [FixedExpense] {
        guard let existing, let profile = appState.profile else { return [] }
        return profile.fixedExpenses(chargedTo: existing.id)
    }
    private var effectiveCurrency: String { currencyCode.isEmpty ? appState.currencyCode : currencyCode }
    private var rate: Decimal { Decimal(string: rateText.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
    private var canSave: Bool {
        guard !institution.trimmingCharacters(in: .whitespaces).isEmpty, (remaining?.kurus ?? 0) > 0 else { return false }
        if kind == .creditCard { return payoffChoice != .fixed || MoneyParser.parse(paymentText) != nil }
        return MoneyParser.parse(paymentText) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Kurum, örn. Garanti", text: $institution)
                    Picker("Tür", selection: $kind.animation(.snappy)) {
                        Text("Kredi kartı").tag(Debt.Kind.creditCard)
                        Text("Kredi").tag(Debt.Kind.loan)
                        Text("Taksit").tag(Debt.Kind.installment)
                        Text("Kişiye borç").tag(Debt.Kind.personal)
                    }
                }
                Section {
                    CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { currencyCode = $0 == appState.currencyCode ? "" : $0 }))
                    MoneyField(text: $remainingText, placeholder: "0", symbol: Currency.symbol(for: effectiveCurrency))
                        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    if kind == .creditCard {
                        if !linkedExpenses.isEmpty {
                            LabeledContent("Karttan çekilen giderler", value: linkedExpenses.map(\.name).joined(separator: ", "))
                                .font(Typography.caption)
                        }
                        LabeledContent("Kart limiti") {
                            TextField("60.000", text: $limitText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .onChange(of: limitText) { _, value in
                                    let formatted = MoneyInputFormatter.format(value)
                                    if formatted != value { limitText = formatted }
                                }
                        }
                    }
                } header: {
                    Text(kind == .creditCard ? "Devreden borç" : "Kalan borç")
                } footer: {
                    if kind == .creditCard {
                        Text("Ekstreden bu ay ödemeyeceğin ya da taksitli kısım. Karta bağlı sabit giderler ve uygulamaya girdiğin kart harcamaları bütçeden zaten düşüyor; onları buraya ekleme.")
                    }
                }
                Section("Günler") {
                    if kind == .creditCard {
                        Picker("Hesap kesim", selection: $statementDay) { ForEach(1...31, id: \.self) { Text("\($0)").tag($0) } }
                    }
                    Picker(kind == .creditCard ? "Son ödeme" : "Taksit günü", selection: $dueDay) { ForEach(1...31, id: \.self) { Text("\($0)").tag($0) } }
                }
                Section {
                    if kind != .installment {
                        LabeledContent("Aylık faiz %") {
                            TextField("3,75", text: $rateText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                    }
                    if kind == .creditCard {
                        Picker("Ödeme planı", selection: $payoffChoice.animation(.snappy)) {
                            Text("Asgari").tag(PayoffChoice.minimum)
                            Text("Sabit tutar").tag(PayoffChoice.fixed)
                            Text("Tamamı").tag(PayoffChoice.full)
                        }
                        .pickerStyle(.segmented)
                        if payoffChoice == .fixed {
                            MoneyField(text: $paymentText, placeholder: "Aylık ödeme", symbol: Currency.symbol(for: effectiveCurrency))
                                .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                        }
                    } else {
                        MoneyField(text: $paymentText, placeholder: "Aylık taksit", symbol: Currency.symbol(for: effectiveCurrency))
                            .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                        LabeledContent("Kalan taksit sayısı") {
                            TextField("6", text: $installmentsText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                    }
                } header: {
                    Text("Ödeme")
                } footer: {
                    if kind == .creditCard {
                        Text("Faiz, kartın para birimine göre ülke standardıyla geldi (₺ aylık %3,75; £ %2,1 ≈ %24,9 yıllık). Ekstrende farklı yazıyorsa değiştir. Asgari: limit 100.000 TL ve altında dönem borcunun %20'si, üstünde %40'ı (BDDK, Ekim 2026).")
                    } else {
                        Text("Aylık faiz: borç bir ay beklediğinde yüzde kaç büyüyor. Yıllık (APR) biliyorsan 12'ye böl.")
                    }
                }
                if existing == nil {
                    Section {
                        Toggle("Bu ayın ödemesi yapıldı", isOn: $alreadyPaidThisMonth)
                    } footer: {
                        Text("Girdiğin kalan borç ödeme sonrası tutarsa aç; takvimde ödendi görünür, borç tekrar düşmez.")
                    }
                } else {
                    Section { Button("Sil", role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Yeni borç" : "Borcu düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(!canSave) }
            }
            .onAppear(perform: applyDefaultRate)
            .onChange(of: effectiveCurrency) { _, _ in applyDefaultRate() }
            .confirmationDialog("Bu borç silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    guard let existing else { return }
                    Task { await appState.delete(debt: existing); dismiss() }
                }
            }
        }
    }

    private static func rateString(_ rate: Decimal) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// Yeni kayıtta faiz boşsa ya da hâlâ bizim yazdığımız değerse, seçili para biriminin standardını yazar.
    private func applyDefaultRate() {
        guard existing == nil, rateText.isEmpty || rateText == autoRateText else { return }
        let suggested = Self.rateString(Currency.defaultCardMonthlyRatePercent(for: effectiveCurrency))
        rateText = suggested
        autoRateText = suggested
    }

    private func save() {
        guard let remaining else { return }
        let payment = MoneyParser.parse(paymentText) ?? .zero
        let payoff: Debt.CardPayoff = switch payoffChoice {
        case .minimum: .minimum
        case .fixed: .fixed(payment)
        case .full: .full
        }
        let debt = Debt(
            id: existing?.id ?? UUID(),
            institution: institution.trimmingCharacters(in: .whitespaces),
            kind: kind,
            remaining: remaining,
            limit: kind == .creditCard ? MoneyParser.parse(limitText) : nil,
            statementDay: kind == .creditCard ? statementDay : nil,
            dueDay: dueDay,
            monthlyRatePercent: kind == .installment ? 0 : rate,
            monthlyPayment: kind == .creditCard ? .zero : payment,
            remainingInstallments: kind == .creditCard ? nil : Int(installmentsText),
            cardPayoff: payoff,
            isActive: existing?.isActive ?? true,
            currencyCode: currencyCode.isEmpty ? nil : currencyCode
        )
        Task {
            await appState.upsert(debt: debt)
            if existing == nil, alreadyPaidThisMonth { await appState.markCurrentPaymentAlreadyPaid(for: debt.id) }
            dismiss()
        }
    }
}

#Preview {
    EditDebtView(debt: nil).environment(PreviewData.populatedState())
}
