import Foundation
import SwiftData

@Model final class Entry {
    @Attribute(.unique) var id: UUID
    var timestamp: Date
    var cents: Int64
    var kind: String
    var reason: String
    var notes: String
    init(id: UUID = UUID(), timestamp: Date = .now, cents: Int64, kind: String, reason: String, notes: String = "") {
        self.id = id; self.timestamp = timestamp; self.cents = cents; self.kind = kind; self.reason = reason; self.notes = notes
    }
    var signed: Int64 { kind == "withdrawal" ? -cents : cents }
    var reference: String { "SV-" + id.uuidString }
}

enum LedgerError: LocalizedError {
    case invalid, negative, overflow
    var errorDescription: String? {
        switch self {
        case .invalid: "Enter a valid USD amount with at most two decimal places and a reason."
        case .negative: "This change would make a balance negative. Check this and later transactions."
        case .overflow: "This amount exceeds the supported balance limit."
        }
    }
}
enum Money {
    static func parse(_ text: String) throws -> Int64 {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard value.range(of: "^[0-9]+(\\.[0-9]{1,2})?$", options: .regularExpression) != nil,
              let decimal = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), decimal <= Decimal(Int64.max / 100) else { throw LedgerError.invalid }
        return NSDecimalNumber(decimal: decimal * 100).int64Value
    }
    static func format(_ cents: Int64) -> String { (Decimal(cents) / 100).formatted(.currency(code: "USD")) }
    static func input(_ cents: Int64) -> String { NSDecimalNumber(decimal: Decimal(cents) / 100).stringValue }
}
enum Ledger {
    static func ordered(_ entries: [Entry]) -> [Entry] { entries.sorted { $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp < $1.timestamp } }
    static func balances(_ entries: [Entry]) throws -> [UUID: Int64] {
        var balance: Int64 = 0; var result: [UUID: Int64] = [:]
        for entry in ordered(entries) {
            guard entry.cents >= 0, entry.kind == "opening" || entry.cents > 0 else { throw LedgerError.invalid }
            let (next, overflow) = balance.addingReportingOverflow(entry.signed)
            guard !overflow else { throw LedgerError.overflow }
            guard next >= 0 else { throw LedgerError.negative }
            balance = next; result[entry.id] = balance
        }
        return result
    }
    static func total(_ entries: [Entry]) -> Int64 { guard let last = ordered(entries).last else { return 0 }; return (try? balances(entries)[last.id]) ?? 0 }
}
