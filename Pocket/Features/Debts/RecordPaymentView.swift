import SwiftUI
import PocketCore

/// Kart ödemesini elle kaydet: tutar (varsayılan aylık plan) ve tarih. Bakiye bu kadar düşer.
struct RecordPaymentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let debt: Debt
    @State private var amountText = ""
    @State private var date = Date.now

    private var currency: String { debt.currencyCode ?? appState.currencyCode }
    private var amount: Money? { MoneyParser.parse(amountText) }
    private var canSave: Bool { (amount?.kurus ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MoneyField(text: $amountText, placeholder: "0", symbol: Currency.symbol(for: currency))
                        .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    DatePicker("Tarih", selection: $date, in: ...Date.now, displayedComponents: .date)
                } header: {
                    Text("Ne kadar ödedin?")
                } footer: {
                    Text("Bakiye bu kadar düşer. Kart ekstrendeki borçla uyuşmazsa borcu düzenleyip elle yazabilirsin.")
                }
                if let amount {
                    Section {
                        LabeledContent("Kart borcu", value: max(debt.remaining - amount, .zero).formatted(currencyCode: currency))
                    } footer: {
                        // NOT: Fazla ödeme engellenmez (ekstre kayıtlı borçtan büyük olabilir) ama söylenir;
                        // yanlışlıkla bir sıfır fazla yazmak bütçeyi on binlerce lira eksiye düşürür.
                        if amount > debt.remaining {
                            Text("Kayıtlı borçtan \((amount - debt.remaining).formatted(currencyCode: currency)) fazla. Tamamı bu ayın bütçesinden düşer; yanlışsa düzelt.")
                                .foregroundStyle(Theme.danger)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(debt.institution)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        guard let amount else { return }
                        Task { await appState.recordPayment(debtID: debt.id, amount: amount, on: date); dismiss() }
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear { if amountText.isEmpty, !debt.plannedPayment.isZero { amountText = debt.plannedPayment.formattedPlain() } }
        }
    }
}

#Preview {
    RecordPaymentView(debt: PreviewData.profile.debts[0]).environment(PreviewData.populatedState())
}
