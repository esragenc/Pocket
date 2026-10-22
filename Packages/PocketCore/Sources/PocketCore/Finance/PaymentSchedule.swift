import Foundation

/// Bir döngü içindeki tek ödeme: sabit gider ya da borç taksidi, hangi gün, ödendi mi.
public struct PaymentDue: Identifiable, Hashable, Sendable {
    public enum Source: Hashable, Sendable {
        case fixed(FixedExpense)
        case debt(Debt)
    }

    public var id: UUID
    public var source: Source
    public var dueDate: Date
    public var isPaid: Bool

    public init(expense: FixedExpense, dueDate: Date, isPaid: Bool) {
        self.id = expense.id
        self.source = .fixed(expense)
        self.dueDate = dueDate
        self.isPaid = isPaid
    }

    public init(debt: Debt, dueDate: Date, isPaid: Bool) {
        self.id = debt.id
        self.source = .debt(debt)
        self.dueDate = dueDate
        self.isPaid = isPaid
    }

    public var title: String {
        switch source {
        case .fixed(let expense): expense.name
        case .debt(let debt): debt.institution
        }
    }

    public var amount: Money {
        switch source {
        case .fixed(let expense): expense.amount
        case .debt(let debt): debt.plannedPayment
        }
    }

    /// Ödemenin kendi para birimi; nil ise ana birim.
    public var currencyCode: String? {
        switch source {
        case .fixed(let expense): expense.currencyCode
        case .debt(let debt): debt.currencyCode
        }
    }

    public var isDebt: Bool {
        if case .debt = source { return true }
        return false
    }

    /// Eski API ile uyum: sabit giderse döner.
    public var expense: FixedExpense? {
        if case .fixed(let expense) = source { return expense }
        return nil
    }

    public enum Status: Hashable, Sendable {
        case paid
        case overdue
        case dueSoon(daysLeft: Int)
        case upcoming(daysLeft: Int)
    }

    public func status(on today: Date, calendar: Calendar = .current) -> Status {
        if isPaid { return .paid }
        let startOfToday = calendar.startOfDay(for: today)
        let days = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: dueDate)).day ?? 0
        if days < 0 { return .overdue }
        if days <= 2 { return .dueSoon(daysLeft: days) }
        return .upcoming(daysLeft: days)
    }
}

/// Sabit giderleri ve taksitli borçları döngünün takvimine yerleştirir. Kredi kartları takvime girmez;
/// kart ödemesi Borçlar sekmesinde elle kaydedilir.
public enum PaymentSchedule {
    /// Döngüdeki ödemeler, vade sırasıyla. Yıllık giderler sadece kendi ayında görünür.
    public static func payments(for expenses: [FixedExpense], debts: [Debt] = [], in cycle: Cycle, paidIDs: Set<UUID>, calendar: Calendar = .current) -> [PaymentDue] {
        let fixed = expenses
            .filter(\.isActive)
            .compactMap { expense -> PaymentDue? in
                let yearlyMonth: Int? = { if case .yearly(let month) = expense.recurrence { return month }; return nil }()
                guard let dueDate = dueDate(day: expense.dueDay, onlyMonth: yearlyMonth, in: cycle, calendar: calendar) else { return nil }
                return PaymentDue(expense: expense, dueDate: dueDate, isPaid: paidIDs.contains(expense.id))
            }
        let debtPayments = debts
            .filter { $0.isActive && $0.kind != .creditCard && !$0.remaining.isZero }
            .compactMap { debt -> PaymentDue? in
                guard let dueDate = dueDate(day: debt.dueDay, onlyMonth: nil, in: cycle, calendar: calendar) else { return nil }
                return PaymentDue(debt: debt, dueDate: dueDate, isPaid: paidIDs.contains(debt.id))
            }
        return (fixed + debtPayments).sorted { $0.dueDate < $1.dueDate }
    }

    /// Vade gününün döngü içine düşen tarihi. Döngü iki ayı kapsayabilir (15 Eylül – 15 Ekim),
    /// bu yüzden başlangıç ayı ve sonraki ay sırayla denenir.
    static func dueDate(day: Int, onlyMonth: Int?, in cycle: Cycle, calendar: Calendar) -> Date? {
        let candidates = [cycle.start, calendar.date(byAdding: .month, value: 1, to: cycle.start) ?? cycle.start]
        for monthAnchor in candidates {
            var components = calendar.dateComponents([.year, .month], from: monthAnchor)
            if let onlyMonth, components.month != onlyMonth { continue }
            let daysInMonth = calendar.range(of: .day, in: .month, for: monthAnchor)?.count ?? 28
            components.day = min(day, daysInMonth)
            components.hour = 9
            guard let date = calendar.date(from: components) else { continue }
            if cycle.contains(date) { return date }
        }
        return nil
    }
}
