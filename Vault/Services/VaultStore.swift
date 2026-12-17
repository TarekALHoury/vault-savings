import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

@MainActor @Observable final class VaultStore {
    var error: String?
    @ObservationIgnored private var noticeDismissal: Task<Void, Never>?
    var notice: String? {
        didSet {
            noticeDismissal?.cancel()
            guard notice != nil else { return }
            noticeDismissal = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(5)) }
                catch { return }
                guard !Task.isCancelled else { return }
                self?.notice = nil
            }
        }
    }
    var deleted: Entry?
    func save(_ context: ModelContext, entries: [Entry], editing: Entry? = nil, kind: String, amount: String, reason: String, notes: String) -> Bool {
        do {
            let cents = try Money.parse(amount)
            guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw LedgerError.invalid }
            let candidate = Entry(id: editing?.id ?? UUID(), timestamp: editing?.timestamp ?? .now, cents: cents, kind: kind, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines), notes: notes)
            _ = try Ledger.balances(entries.filter { $0.id != candidate.id } + [candidate])
            if let editing { editing.cents = cents; editing.reason = candidate.reason; editing.notes = notes } else { context.insert(candidate) }
            try context.save()
            notice = editing == nil ? "Savings updated" : "Transaction updated"
            #if canImport(UIKit)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            return true
        } catch { context.rollback(); self.error = error.localizedDescription; return false }
    }
    func delete(_ entry: Entry, context: ModelContext, entries: [Entry]) -> Bool {
        do {
            _ = try Ledger.balances(entries.filter { $0.id != entry.id })
            let snapshot = Entry(id: entry.id, timestamp: entry.timestamp, cents: entry.cents, kind: entry.kind, reason: entry.reason, notes: entry.notes)
            context.delete(entry); try context.save(); deleted = snapshot; notice = "Transaction deleted"; return true
        } catch { context.rollback(); self.error = error.localizedDescription; return false }
    }
    func undo(_ context: ModelContext, entries: [Entry]) {
        guard let deleted else { return }
        do { _ = try Ledger.balances(entries + [deleted]); context.insert(deleted); try context.save(); self.deleted = nil; notice = "Deletion undone" }
        catch { context.rollback(); self.error = error.localizedDescription }
    }
    func export(_ entries: [Entry], all: [Entry]) throws -> URL {
        let balances = try Ledger.balances(all)
        func quote(_ value: String) -> String {
            let safe = ["=", "+", "-", "@", "\t", "\r"].contains(where: value.hasPrefix) ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = ["ID,Date,Type,Reason,Notes,Amount USD,Balance USD"]
        rows += Ledger.ordered(entries).map { e in [e.reference, e.timestamp.ISO8601Format(), e.kind, e.reason, e.notes, Money.input(e.signed), Money.input(balances[e.id] ?? 0)].map(quote).joined(separator: ",") }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Vault-\(UUID().uuidString).csv")
        try rows.joined(separator: "\r\n").write(to: url, atomically: true, encoding: .utf8); return url
    }
}
