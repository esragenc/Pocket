import SwiftUI
import PocketCore

/// Zarf şablonu: her ay kopyalanan zarf listesi. Ad, pay, kategoriler, birikim bayrağı.
struct EnvelopeTemplateView: View {
    @Environment(AppState.self) private var appState
    @State private var editing: Envelope?
    @State private var isAdding = false

    private var template: [Envelope] { appState.profile?.envelopeTemplate ?? [] }
    private var percentTotal: Int { EnvelopeAllocator.percentTotal(of: template) }

    var body: some View {
        Form {
            Section {
                ForEach(template.sorted { $0.sortOrder < $1.sortOrder }) { envelope in
                    Button { editing = envelope } label: {
                        HStack(spacing: Spacing.m) {
                            let colors = Theme.colors(for: envelope.colorToken)
                            Image(systemName: envelope.symbol).frame(width: 30, height: 30)
                                .background(colors.fill, in: Circle()).foregroundStyle(colors.ink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(envelope.name).foregroundStyle(Theme.textPrimary)
                                Text(categoryNames(envelope)).font(Typography.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Text(allocationText(envelope)).monospacedDigit().foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                Button { isAdding = true } label: { Label("Zarf ekle", systemImage: "plus") }
            } footer: {
                Text(percentTotal == 100 ? "Yüzdeler tam 100." : "Yüzdeler toplamı %\(percentTotal). 100'ün altı serbest kalır, üstü uyarı verir.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .themedFormRows()
        .navigationTitle("Zarf şablonu")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { envelope in EditEnvelopeView(envelope: envelope) }
        .sheet(isPresented: $isAdding) { EditEnvelopeView(envelope: nil) }
    }

    private func categoryNames(_ envelope: Envelope) -> String {
        if envelope.isSavings { return String(localized: "Birikim, harcanmaz") }
        let names = envelope.categoryIDs.compactMap { appState.category(for: $0)?.name }
        return names.isEmpty ? String(localized: "Kategori bağlı değil") : names.joined(separator: ", ")
    }

    private func allocationText(_ envelope: Envelope) -> String {
        switch envelope.allocation {
        case .percent(let percent): "%\(percent)"
        case .amount(let money): money.formatted(currencyCode: appState.currencyCode)
        }
    }
}

/// Tek zarfın düzenleme formu.
struct EditEnvelopeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private let existing: Envelope?
    @State private var name: String
    @State private var usesPercent: Bool
    @State private var percent: Int
    @State private var amountText: String
    @State private var isSavings: Bool
    @State private var colorToken: CategoryColorToken
    @State private var symbol: String
    @State private var categoryIDs: Set<SpendingCategory.ID>
    @State private var confirmDelete = false

    private let symbols = ["house.fill", "sparkles", "leaf.fill", "cart.fill", "car.fill", "heart.fill", "gift.fill", "airplane", "book.fill", "pawprint.fill"]

    init(envelope: Envelope?) {
        existing = envelope
        _name = State(initialValue: envelope?.name ?? "")
        _isSavings = State(initialValue: envelope?.isSavings ?? false)
        _colorToken = State(initialValue: envelope?.colorToken ?? .pond)
        _symbol = State(initialValue: envelope?.symbol ?? "sparkles")
        _categoryIDs = State(initialValue: Set(envelope?.categoryIDs ?? []))
        switch envelope?.allocation {
        case .amount(let money):
            _usesPercent = State(initialValue: false)
            _percent = State(initialValue: 10)
            _amountText = State(initialValue: money.formattedPlain())
        case .percent(let value):
            _usesPercent = State(initialValue: true)
            _percent = State(initialValue: value)
            _amountText = State(initialValue: "")
        case nil:
            _usesPercent = State(initialValue: true)
            _percent = State(initialValue: 10)
            _amountText = State(initialValue: "")
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (usesPercent || MoneyParser.parse(amountText) != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ad, örn. Keyif", text: $name)
                    Toggle("Birikim zarfı", isOn: $isSavings)
                } footer: {
                    Text("Birikim zarfı harcanmaz; payı 'bugün kalan' hesabından düşer.")
                }
                Section("Pay") {
                    Picker("Pay türü", selection: $usesPercent) {
                        Text("Yüzde").tag(true)
                        Text("Sabit tutar").tag(false)
                    }
                    .pickerStyle(.segmented)
                    if usesPercent {
                        Stepper("%\(percent)", value: $percent, in: 0...100, step: 5)
                    } else {
                        MoneyField(text: $amountText, placeholder: "0")
                            .listRowInsets(EdgeInsets(top: Spacing.s, leading: Spacing.m, bottom: Spacing.s, trailing: Spacing.m))
                    }
                }
                if !isSavings {
                    Section("Kategoriler") {
                        // NOT: LazyVGrid, görünür hücreleri tembel kurar; chip ızgarası için en hafif yol.
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Spacing.s)], alignment: .leading, spacing: Spacing.s) {
                            ForEach(appState.categories.sorted { $0.sortOrder < $1.sortOrder }) { category in
                                Button {
                                    if categoryIDs.contains(category.id) { categoryIDs.remove(category.id) } else { categoryIDs.insert(category.id) }
                                } label: {
                                    CategoryChip(title: category.name, symbol: category.symbol, colors: Theme.colors(for: category.colorToken), isSelected: categoryIDs.contains(category.id))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                }
                Section("Görünüm") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.s) {
                            ForEach(CategoryColorToken.allCases, id: \.self) { token in
                                let colors = Theme.colors(for: token)
                                Circle().fill(colors.ink).frame(width: 28, height: 28)
                                    .overlay(Circle().strokeBorder(Theme.textPrimary, lineWidth: token == colorToken ? 2 : 0))
                                    .onTapGesture { colorToken = token }
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.s) {
                            ForEach(symbols, id: \.self) { candidate in
                                Image(systemName: candidate).frame(width: 36, height: 36)
                                    .background(candidate == symbol ? Theme.accentSoft : Theme.surfaceRaised, in: Circle())
                                    .foregroundStyle(candidate == symbol ? Theme.accentDeep : Theme.textSecondary)
                                    .onTapGesture { symbol = candidate }
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                }
                if existing != nil {
                    Section { Button("Sil", role: .destructive) { confirmDelete = true } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .themedFormRows()
            .navigationTitle(existing == nil ? "Yeni zarf" : "Zarfı düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(!canSave) }
            }
            .confirmationDialog("Bu zarf silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    var template = appState.profile?.envelopeTemplate ?? []
                    template.removeAll { $0.id == existing?.id }
                    Task { await appState.updateEnvelopeTemplate(template); dismiss() }
                }
            }
        }
    }

    private func save() {
        var template = appState.profile?.envelopeTemplate ?? []
        let allocation: Allocation = usesPercent ? .percent(percent) : .amount(MoneyParser.parse(amountText) ?? .zero)
        let envelope = Envelope(
            id: existing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            symbol: symbol,
            colorToken: colorToken,
            allocation: allocation,
            categoryIDs: isSavings ? [] : Array(categoryIDs),
            isSavings: isSavings,
            sortOrder: existing?.sortOrder ?? template.count
        )
        if let index = template.firstIndex(where: { $0.id == envelope.id }) {
            template[index] = envelope
        } else {
            template.append(envelope)
        }
        Task { await appState.updateEnvelopeTemplate(template); dismiss() }
    }
}

#Preview {
    NavigationStack { EnvelopeTemplateView() }.environment(PreviewData.populatedState())
}
