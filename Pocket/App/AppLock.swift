import Foundation
import LocalAuthentication
import Observation
import SwiftUI

/// Face ID / Touch ID kilidi. Ayar cihazda tutulur (yedeğe girmez); uygulama öne gelince kilitlenir.
///
/// NOT: `LocalAuthentication` biyometri ister; başarısızsa cihaz şifresine düşer (`.deviceOwnerAuthentication`).
/// Simülatörde Features > Face ID menüsünden eşleştirme ve başarılı/başarısız deneme yapılabilir.
@MainActor
@Observable
final class AppLock {
    private static let key = "appLockEnabled"

    var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.key) }
    }
    private(set) var isLocked: Bool
    private(set) var lastError: String?
    /// Uygulamanın arka plana gittiği an; öne gelince ne kadar kaldığına bakılır.
    private var backgroundedAt: Date?
    /// Bu süreden kısa arka plan geçişleri (sistem izni, Face ID penceresi, paylaşım sayfası) kilitlemez.
    private let gracePeriod: TimeInterval = 5

    init() {
        let enabled = UserDefaults.standard.bool(forKey: Self.key)
        isEnabled = enabled
        isLocked = enabled
    }

    var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return String(localized: "Cihaz şifresi")
        }
    }

    /// Arka plana geçişi not eder; kilit kararı öne gelince verilir.
    ///
    /// NOT: Önceden her `.background` anında kilitleniyordu. iOS bazı sistem pencerelerinde (izin, biyometri,
    /// paylaşım) sahneyi kısa süre arka plana alıp geri getiriyor; bu da kaydettikten hemen sonra Face ID
    /// istemesine yol açıyordu. Şimdi sadece gerçekten uzak kalınca kilitlenir.
    func didEnterBackground() {
        guard isEnabled else { return }
        if backgroundedAt == nil { backgroundedAt = .now }
    }

    func didBecomeActive() {
        defer { backgroundedAt = nil }
        guard isEnabled, let backgroundedAt else { return }
        if Date.now.timeIntervalSince(backgroundedAt) >= gracePeriod { isLocked = true }
    }

    func unlock() async {
        guard isLocked else { return }
        let context = LAContext()
        context.localizedCancelTitle = String(localized: "Vazgeç")
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Pocket'ı açmak için kimliğini doğrula"))
            if ok { isLocked = false; lastError = nil }
        } catch {
            lastError = error.localizedDescription
        }
    }
}

/// Kilit ekranı: içerik bulanık, ortada tek buton.
struct LockScreenOverlay: View {
    var lock: AppLock

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Spacing.l) {
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Theme.accentDeep)
                Text("Pocket kilitli").font(Typography.title).foregroundStyle(Theme.textPrimary)
                Button { Task { await lock.unlock() } } label: {
                    Label("\(lock.biometryName) ile aç", systemImage: "faceid")
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 260)
                if let error = lock.lastError {
                    Text(error).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(Spacing.xl)
        }
        .task { await lock.unlock() }
    }
}
