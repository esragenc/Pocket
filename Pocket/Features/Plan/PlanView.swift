import SwiftUI
import PocketCore

/// Maaş günü ritüeli: gelir ve sabit giderleri göster, bu aya özel ek harcamaları al,
/// zarf paylarını göster ve onayla. Onaylanmasa da uygulama şablonla çalışır.
struct PlanView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var extras: [PlannedExtra] = []
    @State private var envelopes: [Envelope] = []
    @State private var newExtraName = ""
    @State private var newExtraAmount = ""

    private var profile: Profile? { appState.activeProfile }
    private var currency: String { appState.currencyCode }

    private var afterFixed: Money { profile?.availableForSpending ?? .zero }
    private var extrasTotal: Money { extras.map(\.amount).sum() }
    private var afterExtras: Money { afterFixed - extrasTotal }
    private var planned: [Envelope.ID: Money] { EnvelopeAllocator.planned(for: envelopes, available: afterExtras) }
    private var percentTotal: Int { EnvelopeAllocator.percentTotal(of: envelopes) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    overview
                    extrasSection
                    envelopesSection
                    Button { confirm() } label: { Text("Planı onayla") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .padding(Spacing.l)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Bu ayın planı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Sonra") { dismiss() } }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        // NOT: `.onAppear` ilk görünümde çalışır; mevcut planı yerel taslağa kopyalarız.
        // Kullanıcı "Sonra" derse taslak atılır, AppState'e dokunulmaz.
        .onAppear {
            guard envelopes.isEmpty, let plan = appState.plan else { return }
            extras = plan.extras
            envelopes = plan.envelopes
        }
    }

    private var overview: some View {
        Card {
            VStack(spacing: Spacing.s) {
                row("Gelir", profile?.monthlyIncome ?? .zero)
                row("Sabit giderler", (profile?.fixedExpensesTotal ?? .zero), negative: true)
                row("Planlı ek harcamalar", extrasTotal, negative: true)
                Divider().overlay(Theme.line)
                HStack {
                    Text("Zarflara dağıtılacak").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    AmountText(amount: afterExtras, currencyCode: currency, font: Typography.title, color: afterExtras.isNegative ? Theme.danger : Theme.accentDeep)
                }
                if afterExtras.isNegative {
                    Text("Gelir giderleri karşılamıyor. Önce ek harcamaları ve abonelikleri gözden geçir.")
                        .font(Typography.caption).foregroundStyle(Theme.danger)
                }
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ amount: Money, negative: Bool = false) -> some View {
        HStack {
            Text(title).font(Typography.callout).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text((negative && !amount.isZero ? "−" : "") + amount.formatted(currencyCode: currency))
                .font(Typography.callout).monospacedDigit().foregroundStyle(Theme.textPrimary)
        }
    }

    private var extrasSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Bu aya özel harcamalar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
            Text("Tatil, hediye, doktor gibi. Peşin düşer, zarflara girmez.")
                .font(Typography.caption).foregroundStyle(Theme.textSecondary)
            ForEach(extras) { extra in
                HStack {
                    Text(extra.name).font(Typography.body).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(extra.amount.formatted(currencyCode: currency)).font(Typography.body).monospacedDigit()
                    Button {
                        withAnimation(.snappy) { extras.removeAll { $0.id == extra.id } }
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(Spacing.m)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
            }
            HStack(spacing: Spacing.s) {
                TextField("Ad", text: $newExtraName)
                    .padding(Spacing.m)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
                TextField("Tutar", text: $newExtraAmount)
                    .keyboardType(.decimalPad)
                    .frame(width: 110)
                    .padding(Spacing.m)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous))
                Button { addExtra() } label: {
                    Image(systemName: "plus").font(.headline).frame(width: 44, height: 44)
                        .background(Theme.accentButton, in: Circle()).foregroundStyle(Theme.onAccentButton)
                }
                .buttonStyle(.plain)
                .disabled(newExtraName.trimmingCharacters(in: .whitespaces).isEmpty || MoneyParser.parse(newExtraAmount) == nil)
            }
        }
    }

    private var envelopesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Zarflar").font(Typography.label).foregroundStyle(Theme.textSecondary).textCase(.uppercase)
                Spacer()
                Text("%\(percentTotal)")
                    .font(Typography.caption).monospacedDigit()
                    .foregroundStyle(percentTotal > 100 ? Theme.danger : Theme.textSecondary)
            }
            ForEach($envelopes) { $envelope in
                EnvelopeAllocationRow(envelope: $envelope, planned: planned[envelope.id] ?? .zero, currencyCode: currency)
            }
            if percentTotal > 100 {
                Text("Yüzdeler 100'ü aşıyor; zarflar harcanabilirden fazlasını istiyor.")
                    .font(Typography.caption).foregroundStyle(Theme.danger)
            }
        }
    }

    private func addExtra() {
        guard let amount = MoneyParser.parse(newExtraAmount) else { return }
        withAnimation(.snappy) {
            extras.append(PlannedExtra(name: newExtraName.trimmingCharacters(in: .whitespaces), amount: amount))
        }
        newExtraName = ""
        newExtraAmount = ""
    }

    private func confirm() {
        let plan = SpendingPlan(envelopes: envelopes, extras: extras, isConfirmed: true)
        Task { await appState.confirmPlan(plan); dismiss() }
    }
}

/// Plan ekranında bir zarfın payı: yüzde stepper'ı ve hesaplanan tutar.
struct EnvelopeAllocationRow: View {
    @Binding var envelope: Envelope
    var planned: Money
    var currencyCode: String

    private var colors: Theme.CategoryColors { Theme.colors(for: envelope.colorToken) }

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: envelope.symbol)
                .font(.callout.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(colors.fill, in: Circle())
                .foregroundStyle(colors.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(envelope.name).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text(planned.formatted(currencyCode: currencyCode)).font(Typography.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            switch envelope.allocation {
            case .percent(let percent):
                Stepper("%\(percent)", value: Binding(
                    get: { percent },
                    set: { envelope.allocation = .percent(min(max($0, 0), 100)) }
                ), step: 5)
                .font(Typography.headline.monospacedDigit())
                .fixedSize()
            case .amount:
                Text("sabit").font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(Spacing.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

#Preview {
    PlanView().environment(PreviewData.populatedState())
}
