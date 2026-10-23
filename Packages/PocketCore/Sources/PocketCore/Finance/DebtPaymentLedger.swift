import Foundation

/// Borç ödemesinin "ödendi / geri al" defteri. Ne düşüldüğünü ay dosyasına yazar; geri alınca aynı tutarı iade eder.
///
/// NOT: Önceki hata buradaydı: geri alırken o anki asgari tutar ekleniyordu, asgari ise küçülmüş borca göre
/// yeniden hesaplandığı için her gidiş-gelişte borç eriyordu. Defter kaydı bunu kapatır ve işlemi
/// tekrarlanabilir (idempotent) yapar: iki kez "ödendi" demek bir kez demekle aynıdır.
public enum DebtPaymentLedger {
    /// Ödendi: `payment` kadar nakit çıkar. Kart için dönem borcu (devreden + bağlı giderler) bu kadar azalır;
    /// artan kısım devredene yazılır. Kalan borçtaki değişim deftere işlenir.
    public static func markPaid(_ debt: inout Debt, payment: Money, charges: Money, in month: inout MonthData, on date: Date = .now) {
        let key = debt.id.uuidString
        guard month.paidDebtDeltas[key] == nil else { return }
        let before = debt.remaining
        debt.remaining = max(before + charges - payment, .zero)
        month.paidDebtDeltas[key] = before - debt.remaining
        month.paidFixedExpenseIDs.insert(debt.id)
        // Ödeme kaydı da düşer: bütçe "bu ay ödenen"i buradan okur, Borçlar'da son ödeme görünür.
        let record = DebtPayment(date: date, amount: payment)
        debt.payments.insert(record, at: 0)
        month.paidDebtPaymentIDs[key] = record.id.uuidString
        if let count = debt.remainingInstallments { debt.remainingInstallments = max(count - 1, 0) }
    }

    /// Geri al: defterdeki tutar aynen iade edilir.
    public static func markUnpaid(_ debt: inout Debt, in month: inout MonthData) {
        let key = debt.id.uuidString
        guard let delta = month.paidDebtDeltas[key] else {
            month.paidFixedExpenseIDs.remove(debt.id)
            return
        }
        debt.remaining = debt.remaining + delta
        if let recordID = month.paidDebtPaymentIDs.removeValue(forKey: key) {
            debt.payments.removeAll { $0.id.uuidString == recordID }
        }
        month.paidDebtDeltas.removeValue(forKey: key)
        month.paidFixedExpenseIDs.remove(debt.id)
        if let count = debt.remainingInstallments { debt.remainingInstallments = count + 1 }
    }

    /// "Bu ayın ödemesini zaten yaptım": borç düşülmez, sadece takvimde ödendi görünür.
    public static func markAlreadyPaid(_ debtID: Debt.ID, in month: inout MonthData) {
        month.paidDebtDeltas[debtID.uuidString] = .zero
        month.paidFixedExpenseIDs.insert(debtID)
    }
}
