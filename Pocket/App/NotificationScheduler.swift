import Foundation
import UserNotifications
import PocketCore

/// Kurulacak bildirimlerin tamamı; AppState hesaplar, scheduler kurar.
struct NotificationPlan {
    var payments: [PaymentDue]
    var cycle: Cycle
    var salaryDay: Int
    /// Bugün zaten harcama girildiyse akşam dürtmesi bugün atlanır, yarına kurulur.
    var skipEveningNudgeToday: Bool
}

/// Bildirim kurma arayüzü. Önizleme ve testlerde boş sürümü kullanılır.
protocol NotificationScheduling: Sendable {
    func requestPermission() async -> Bool
    func schedule(_ plan: NotificationPlan) async
    func cancelAll() async
}

struct NoopNotificationScheduler: NotificationScheduling {
    func requestPermission() async -> Bool { true }
    func schedule(_ plan: NotificationPlan) async {}
    func cancelAll() async {}
}

/// Gerçek kurulum: UNUserNotificationCenter ile yerel bildirimler. Sunucu yok.
///
/// NOT: Her çağrıda önce hepsi silinip yeniden kurulur. Tek tek güncellemekten daha basit ve
/// "hangi bildirim hâlâ geçerli" sorusunu ortadan kaldırır. Yerel bildirim limiti 64, bizim sayımız düşük.
struct LocalNotificationScheduler: NotificationScheduling {
    private let center = UNUserNotificationCenter.current()
    private let calendar = Calendar.current

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func cancelAll() async {
        center.removeAllPendingNotificationRequests()
    }

    func schedule(_ plan: NotificationPlan) async {
        center.removeAllPendingNotificationRequests()
        var requests: [UNNotificationRequest] = []

        for payment in plan.payments {
            let amount = payment.amount.formatted()
            if let twoDaysBefore = calendar.date(byAdding: .day, value: -2, to: payment.dueDate), twoDaysBefore > .now {
                requests.append(request(
                    id: "pay-soon-\(payment.id)",
                    title: String(localized: "Yaklaşan ödeme"),
                    body: String(localized: "\(payment.title) için 2 gün kaldı: \(amount)"),
                    at: twoDaysBefore
                ))
            }
            if payment.dueDate > .now {
                requests.append(request(
                    id: "pay-today-\(payment.id)",
                    title: String(localized: "Bugün son ödeme günü"),
                    body: String(localized: "\(payment.title): \(amount)"),
                    at: payment.dueDate
                ))
            }
        }

        if let evening = nextEvening(skipToday: plan.skipEveningNudgeToday) {
            requests.append(request(
                id: "evening-nudge",
                title: String(localized: "Bugün bir şey harcadın mı?"),
                body: String(localized: "Üç saniye sürer. Unutulan harcama bütçeyi şaşırtır."),
                at: evening
            ))
        }

        if plan.cycle.end > .now {
            requests.append(request(
                id: "cycle-start",
                title: String(localized: "Yeni ay başladı"),
                body: String(localized: "Maaş günün. Gelirini onayla, bu ayın planına bir göz at."),
                at: plan.cycle.end
            ))
        }

        for request in requests {
            try? await center.add(request)
        }
    }

    private func request(id: String, title: String, body: String, at date: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    private func nextEvening(skipToday: Bool) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: .now)
        components.hour = 21
        guard var evening = calendar.date(from: components) else { return nil }
        if skipToday || evening <= .now {
            evening = calendar.date(byAdding: .day, value: 1, to: evening) ?? evening
        }
        return evening
    }
}
