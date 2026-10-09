import SwiftUI
import UniformTypeIdentifiers
import PocketCore

/// Yedek al (JSON), harcamaları CSV olarak paylaş, yedekten geri yükle.
///
/// NOT: `ShareLink` sistem paylaşım sayfasını açar: Dosyalar (iCloud Drive), AirDrop, Mail.
/// Dosyayı önce geçici klasöre yazıyoruz; ShareLink bir URL alır. `fileImporter` ise Dosyalar'dan seçtirir.
struct DataExportView: View {
    @Environment(AppState.self) private var appState
    @State private var backupURL: URL?
    @State private var csvURL: URL?
    @State private var isImporting = false
    @State private var pendingRestore: BackupBundle?
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        Form {
            Section {
                if let backupURL {
                    ShareLink(item: backupURL) { Label("Yedeği paylaş", systemImage: "square.and.arrow.up") }
                } else {
                    Button { Task { await prepareBackup() } } label: { Label("Yedek dosyası hazırla", systemImage: "externaldrive.badge.timemachine") }
                }
                if let csvURL {
                    ShareLink(item: csvURL) { Label("CSV'yi paylaş", systemImage: "tablecells") }
                } else {
                    Button { Task { await prepareCSV() } } label: { Label("CSV hazırla (Excel, Numbers)", systemImage: "tablecells") }
                }
            } header: {
                Text("Dışa aktar")
            } footer: {
                Text("Yedek dosyası tüm veriyi içerir: profil, kategoriler, şablonlar, aylar. iCloud Drive'a kaydedersen telefon değişince geri yüklersin.")
            }
            Section {
                Button(role: .destructive) { isImporting = true } label: { Label("Yedekten geri yükle", systemImage: "arrow.counterclockwise") }
            } footer: {
                Text("Mevcut veri silinir, yedek yazılır. Önce yeni bir yedek almak iyi fikir.")
            }
            if isWorking { Section { ProgressView() } }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .themedFormRows()
        .navigationTitle("Yedek ve dışa aktarma")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            Task { await handleImport(result) }
        }
        .confirmationDialog("Yedek geri yüklensin mi?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), titleVisibility: .visible) {
            Button("Geri yükle ve mevcut veriyi sil", role: .destructive) {
                guard let bundle = pendingRestore else { return }
                Task { await appState.restore(from: bundle); pendingRestore = nil }
            }
        } message: {
            if let bundle = pendingRestore {
                Text("\(bundle.months.count) ay, \(bundle.months.reduce(0) { $0 + $1.expenses.count }) harcama · \(bundle.exportedAt.formatted(.dateTime.day().month().year()))")
            }
        }
        .alert("Olmadı", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func prepareBackup() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let data = try await appState.exportBackupData()
            backupURL = try write(data, name: "Pocket-yedek-\(Date.now.formatted(.iso8601.year().month().day())).json")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareCSV() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let csv = try await appState.exportCSV()
            csvURL = try write(Data(csv.utf8), name: "Pocket-harcamalar.csv")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func write(_ data: Data, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    private func handleImport(_ result: Result<URL, Error>) async {
        do {
            let url = try result.get()
            // NOT: Dosyalar'dan gelen URL güvenlik kapsamlı; okumadan önce erişim açılır, sonra kapatılır.
            guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
            defer { url.stopAccessingSecurityScopedResource() }
            pendingRestore = try BackupService.decode(try Data(contentsOf: url))
        } catch {
            errorMessage = String(localized: "Dosya okunamadı: \(error.localizedDescription)")
        }
    }
}

#Preview {
    NavigationStack { DataExportView() }.environment(PreviewData.populatedState())
}
