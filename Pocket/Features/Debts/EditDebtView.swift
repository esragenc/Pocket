import SwiftUI
import PocketCore

/// Borç ekleme ve düzenleme: kurum, tür, bakiye, aylık ödeme (plan ya da taksit), vade günü.
/// Kartta asgari hesabı yok; bakiye ekstreden yazılır, ödeme Borçlar'da kaydedilir.
struct EditDebtView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: Debt?
    @State private var institution: String
    @State private var kind: Debt.Kind
    @State private var remainingText: String
    @State private var dueDay: Int
    @State private var rateText: String
    @State private var paymentText: String
    @State private var installmentsText: String
    @State private var currencyCode: String
    @State private var confirmDelete = false
    /// Faiz alanına en son bizim yazdığımız değer; kullanıcı değiştirmediyse para birimiyle birlikte güncellenir.
    @State private var autoRateText: String?
    /// Yeni taksitli borç: bu ayın taksiti zaten ödendiyse takvimde ödendi görünür, girilen borç düşülmez.
    @State private var alreadyPaidThisMonth = false

    init(debt: Debt?) {
        existing = debt
        _institution = State(initialValue: debt?.institution ?? "")
        _kind = State(initialValue: debt?.kind ?? .creditCard)
        _remainingText = State(initialValue: debt.map { $0.remaining.formattedPlain() } ?? "")
        _dueDay = State(initialValue: debt?.dueDay ?? 24)
        _rateText = State(initialValue: debt.map { Self.rateString($0.monthlyRatePercent) } ?? "")
        _installmentsText = State(initialValue: debt?.remainingInstallments.map(String.init) ?? "")
        _currencyCode = State(initialValue: debt?.currencyCode ?? "")
        _paymentText = State(initialValue: debt.map { $0.monthlyPayment.isZero ? "" : $0.monthlyPayment.formattedPlain() } ?? "")
    }

    private var remaining: Money? { MoneyParser.parse(remainingText) }
    private var linkedExpenses: [FixedExpense] {
        guard let existing, let profile = appState.profile else { return [] }
        return profile.fixedExpenses(chargedTo: existing.id)
    }
    private var effectiveCurrency: String { currencyCode.isEmpty ? appState.currencyCode : currencyCode }
    private var rate: Decimal { Decimal(string: rateText.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
    /// Kart borcu sıfır olabilir (ekstre kapanmış, kart duruyor); kredi ve taksitte kalan borç ve taksit tutarı şart.
    /// NOT: Önceden sıfır bakiyeli kart düzenlenince "Kaydet" hiç açılmıyordu; plan ya da adı değiştirmek imkânsızdı.
    private var canSave: Bool {
        guard !institution.trimmingCharacters(in: .whitespaces).isEmpty, let remaining, !remaining.isNegative else { return false }
        if kind == .creditCard { return true }
        return remaining.kurus > 0 && MoneyParser.parse(paymentText) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                identitySection
                balanceSection
                paymentSection
                if existing == nil, kind != .creditCard {
                    Section {
                        Toggle("Bu ayın taksiti ödendi", isOn: $alreadyPaidThisMonth)
                    } footer: {
                        Text("Girdiğin bakiye bu ayın taksiti sonrası tutarsa aç; takvimde ödendi görünür, borç tekrar düşmez.")
                    }
                } else if existing != nil {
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

    private var identitySection: some View {
        Section {
            TextField("Kurum, örn. Garanti", text: $institution)
            Picker("Tür", selection: $kind.animation(.snappy)) {
                Text("Kredi kartı").tag(Debt.Kind.creditCard)
                Text("Kredi").tag(Debt.Kind.loan)
                Text("Taksit").tag(Debt.Kind.installment)
                Text("Kişiye borç").tag(Debt.Kind.personal)
            }
        }
    }

    private var balanceSection: some View {
        Section {
            CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { currencyCode = $0 == appState.currencyCode ? "" : $0 }))
            MoneyField(text: $remainingText, placeholder: "0", symbol: Currency.symbol(for: effectiveCurrency))
                .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
            if kind == .creditCard, !linkedExpenses.isEmpty {
                LabeledContent("Karttan çekilen giderler", value: linkedExpenses.map(\.name).joined(separator: ", "))
                    .font(Typography.caption)
            }
        } header: {
            Text(kind == .creditCard ? "Kart borcu" : "Kalan borç")
        } footer: {
            if kind == .creditCard {
                Text("Ekstredeki güncel borç. Her ay buraya gelip güncelle; ödediğini \"Ödeme kaydet\" ile düş.")
            }
        }
    }

    private var paymentSection: some View {
        Section {
            if kind == .creditCard {
                MoneyField(text: $paymentText, placeholder: "Aylık plan (isteğe bağlı)", symbol: Currency.symbol(for: effectiveCurrency))
                    .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
            } else {
                MoneyField(text: $paymentText, placeholder: "Aylık taksit", symbol: Currency.symbol(for: effectiveCurrency))
                    .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                LabeledContent("Kalan taksit sayısı") {
                    TextField("6", text: $installmentsText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
            }
            Picker(kind == .creditCard ? "Son ödeme günü" : "Taksit günü", selection: $dueDay) { ForEach(1...31, id: \.self) { Text("\($0)").tag($0) } }
            if kind != .installment {
                LabeledContent("Aylık faiz %") {
                    TextField("0", text: $rateText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
        } header: {
            Text("Ödeme")
        } footer: {
            if kind == .creditCard {
                Text("Plan girersen ödeme gününe kadar bütçeden o kadar ayrılır; ödeme kaydedince gerçek tutar geçer. Faiz sadece ileriye bakış tahmini için.")
            } else {
                Text("Taksit, Ödemeler takviminde görünür; tik atınca borçtan düşer ve bütçeden çıkar.")
            }
        }
    }

    private static func rateString(_ rate: Decimal) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// Yeni kayıtta faiz boşsa ya da hâlâ bizim yazdığımız değerse, seçili para biriminin standardını yazar.
    private func applyDefaultRate() {
        guard existing == nil, kind == .creditCard, rateText.isEmpty || rateText == autoRateText else { return }
        let suggested = Self.rateString(Currency.defaultCardMonthlyRatePercent(for: effectiveCurrency))
        rateText = suggested
        autoRateText = suggested
    }

    private func save() {
        guard let remaining else { return }
        var debt = Debt(
            id: existing?.id ?? UUID(),
            institution: institution.trimmingCharacters(in: .whitespaces),
            kind: kind,
            remaining: remaining,
            dueDay: dueDay,
            monthlyRatePercent: kind == .installment ? 0 : rate,
            monthlyPayment: MoneyParser.parse(paymentText) ?? .zero,
            remainingInstallments: kind == .creditCard ? nil : Int(installmentsText),
            isActive: existing?.isActive ?? true,
            currencyCode: currencyCode.isEmpty ? nil : currencyCode
        )
        debt.payments = existing?.payments ?? []
        Task {
            await appState.upsert(debt: debt)
            if existing == nil, kind != .creditCard, alreadyPaidThisMonth { await appState.markCurrentPaymentAlreadyPaid(for: debt.id) }
            dismiss()
        }
    }
}

#Preview {
    EditDebtView(debt: nil).environment(PreviewData.populatedState())
}
