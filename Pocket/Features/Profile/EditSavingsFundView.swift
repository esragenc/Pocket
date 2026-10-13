import SwiftUI
import PocketCore

/// Birikim planı: kalan tutar, para birimi, kaç ay daha. Kaydedince plan bu döngüden yeniden başlar.
///
/// NOT: Var olan planı "düzenlemek" yerine her kayıt yeni bir plan açar (başlangıç = bu döngü, toplam = kalan).
/// Böylece geçmiş ayların payı sabit kalır; sadece bundan sonrası değişir. Rapor ve geçmiş bozulmaz.
struct EditSavingsFundView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var totalText = ""
    @State private var currencyCode = ""
    @State private var months = 6
    @State private var confirmDelete = false

    private var existing: SavingsFund? { appState.profile?.savingsFund }
    private var total: Money? { MoneyParser.parse(totalText) }
    private var effectiveCurrency: String { currencyCode.isEmpty ? appState.currencyCode : currencyCode }
    private var canSave: Bool { (total?.kurus ?? 0) > 0 }

    /// Hesap ana birimde yapılır; birikim yabancıysa kurla çevrilir.
    private var plan: RunwayPlan? {
        guard let total, let profile = appState.profile else { return nil }
        let fundInBase = profile.converter.toBase(total, from: currencyCode.isEmpty ? nil : currencyCode)
        return RunwayPlanner.plan(fund: fundInBase, monthlyCommitments: profile.fixedExpensesTotal + profile.debtPaymentsTotal, months: months)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MoneyField(text: $totalText, placeholder: "0", symbol: Currency.symbol(for: effectiveCurrency))
                        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    CurrencyPicker(selection: Binding(get: { effectiveCurrency }, set: { currencyCode = $0 == appState.currencyCode ? "" : $0 }))
                } header: {
                    Text(existing == nil ? "Birikimin" : "Kalan birikim")
                }
                Section {
                    Stepper(value: $months, in: 1...120) {
                        LabeledContent("Kaç ay sürsün", value: "\(months)")
                    }
                } footer: {
                    if let plan {
                        Text(planSummary(plan))
                    }
                }
                if let plan {
                    Section("Her ay") {
                        LabeledContent("Birikimden pay", value: plan.monthlyDraw.formatted(currencyCode: appState.currencyCode))
                        LabeledContent("Sabit gider ve borç", value: plan.monthlyCommitments.formatted(currencyCode: appState.currencyCode))
                        LabeledContent("Harcanabilir") {
                            Text(plan.monthlySpendable.formatted(currencyCode: appState.currencyCode))
                                .foregroundStyle(plan.isFeasible ? Theme.accentDeep : Theme.danger).fontWeight(.semibold)
                        }
                    }
                }
                if existing != nil {
                    Section { Button("Planı kaldır", role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Birikim planı" : "Planı yenile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(!canSave) }
            }
            .confirmationDialog("Birikim planı kaldırılsın mı?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Kaldır", role: .destructive) { Task { await appState.setSavingsFund(nil); dismiss() } }
            } message: {
                Text("Aylık gelir sadece gelir kaynaklarından hesaplanır.")
            }
            .onAppear(perform: loadExisting)
        }
    }

    private func planSummary(_ plan: RunwayPlan) -> String {
        guard plan.isFeasible else {
            return String(localized: "Bu sürede sabit giderler bile karşılanmıyor. Ay sayısını azalt ya da giderleri gözden geçir.")
        }
        guard let profile = appState.profile, let total,
              let maximum = RunwayPlanner.maximumMonths(fund: profile.converter.toBase(total, from: currencyCode.isEmpty ? nil : currencyCode), monthlyCommitments: plan.monthlyCommitments)
        else { return "" }
        return String(localized: "Hiç ek harcama yapmazsan en fazla \(maximum) ay.")
    }

    private func loadExisting() {
        guard let existing, let runway = appState.runway else { return }
        totalText = runway.remaining.formattedPlain()
        currencyCode = existing.currencyCode ?? ""
        months = max(runway.monthsLeft, 1)
    }

    private func save() {
        guard let total else { return }
        let fund = SavingsFund(total: total, currencyCode: currencyCode.isEmpty ? nil : currencyCode, startCycleID: appState.currentCycleID, plannedMonths: months)
        Task { await appState.setSavingsFund(fund); dismiss() }
    }
}

#Preview {
    EditSavingsFundView().environment(PreviewData.savingsState())
}
