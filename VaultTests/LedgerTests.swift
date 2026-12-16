import XCTest
@testable import Vault
final class LedgerTests: XCTestCase {
    func entry(_ cents: Int64, _ kind: String, _ time: Double) -> Entry { Entry(timestamp: Date(timeIntervalSince1970: time), cents: cents, kind: kind, reason: "Test") }
    @MainActor func testDiskPersistence() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("ledger.store")
        let id = UUID()
        do {
            let container = try ModelContainer(for: Entry.self, configurations: ModelConfiguration(url: url))
            container.mainContext.insert(Entry(id: id, cents: 12345, kind: "opening", reason: "Opening balance", notes: "Persist me"))
            try container.mainContext.save()
        }
        let reopened = try ModelContainer(for: Entry.self, configurations: ModelConfiguration(url: url))
        let entries = try reopened.mainContext.fetch(FetchDescriptor<Entry>())
        XCTAssertEqual(entries.first?.id, id)
        XCTAssertEqual(entries.first?.notes, "Persist me")
        XCTAssertEqual(Ledger.total(entries), 12345)
    }
    func testExactCents() throws { XCTAssertEqual(try Money.parse("9.99"), 999); XCTAssertThrowsError(try Money.parse("1.001")); XCTAssertThrowsError(try Money.parse("-1")) }
    func testWithdrawalAndHistory() throws {
        let a = entry(10000, "opening", 1), b = entry(999, "withdrawal", 2), c = entry(250, "deposit", 3)
        let balances = try Ledger.balances([c, a, b]); XCTAssertEqual(balances[b.id], 9001); XCTAssertEqual(balances[c.id], 9251)
    }
    func testOverdraft() { XCTAssertThrowsError(try Ledger.balances([entry(100, "opening", 1), entry(101, "withdrawal", 2)])) }
    func testEditRecalculatesHistory() throws {
        let a = entry(1000, "opening", 1), b = entry(500, "deposit", 2), c = entry(700, "withdrawal", 3)
        b.cents = 300; XCTAssertEqual(try Ledger.balances([a,b,c])[c.id], 600)
        a.cents = 0; XCTAssertThrowsError(try Ledger.balances([a,b,c]))
    }
    func testDeletionValidatesHistoricalBalance() {
        let a = entry(100, "opening", 1), b = entry(500, "withdrawal", 3), c = entry(1000, "deposit", 4)
        XCTAssertThrowsError(try Ledger.balances([a,b,c]))
        XCTAssertEqual(Ledger.total([a,c]), 1100)
    }
    func testZeroAndOverflow() { XCTAssertNoThrow(try Ledger.balances([entry(0, "opening", 1)])); XCTAssertThrowsError(try Ledger.balances([entry(0, "deposit", 1)])); XCTAssertThrowsError(try Ledger.balances([entry(Int64.max, "opening", 1), entry(1, "deposit", 2)])) }
    @MainActor func testDepositAndWithdrawalCreateAccurateHistory() throws {
        let container = try ModelContainer(for: Entry.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let store = VaultStore()
        let opening = Entry(timestamp: .now.addingTimeInterval(-60), cents: 100000, kind: "opening", reason: "Opening balance")
        context.insert(opening)
        try context.save()
        let before = Date.now
        XCTAssertTrue(store.save(context, entries: [opening], kind: "deposit", amount: "50.25", reason: "Monthly savings", notes: "Deposit note"))
        var entries = try context.fetch(FetchDescriptor<Entry>())
        let deposit = try XCTUnwrap(entries.first { $0.kind == "deposit" })
        XCTAssertEqual(deposit.cents, 5025)
        XCTAssertEqual(deposit.reason, "Monthly savings")
        XCTAssertEqual(deposit.notes, "Deposit note")
        XCTAssertGreaterThanOrEqual(deposit.timestamp, before)
        XCTAssertLessThanOrEqual(deposit.timestamp, Date.now)
        XCTAssertEqual(try Ledger.balances(entries)[deposit.id], 105025)
        XCTAssertTrue(store.save(context, entries: entries, kind: "withdrawal", amount: "125.10", reason: "Shopping", notes: "Withdrawal note"))
        entries = try context.fetch(FetchDescriptor<Entry>())
        let withdrawal = try XCTUnwrap(entries.first { $0.kind == "withdrawal" })
        XCTAssertEqual(withdrawal.signed, -12510)
        XCTAssertEqual(withdrawal.reason, "Shopping")
        XCTAssertEqual(withdrawal.notes, "Withdrawal note")
        XCTAssertGreaterThanOrEqual(withdrawal.timestamp, deposit.timestamp)
        XCTAssertLessThanOrEqual(withdrawal.timestamp, Date.now)
        XCTAssertEqual(try Ledger.balances(entries)[withdrawal.id], 92515)
        XCTAssertEqual(Ledger.total(entries), 92515)
        XCTAssertFalse(store.save(context, entries: entries, kind: "withdrawal", amount: "925.16", reason: "Too much", notes: ""))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Entry>()).count, 3)
        XCTAssertEqual(Ledger.total(try context.fetch(FetchDescriptor<Entry>())), 92515)
    }
    @MainActor func testPersistenceAndUndo() throws {
        let container = try ModelContainer(for: Entry.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext; let store = VaultStore()
        XCTAssertTrue(store.save(context, entries: [], kind: "opening", amount: "100", reason: "Opening", notes: ""))
        var entries = try context.fetch(FetchDescriptor<Entry>())
        XCTAssertTrue(store.save(context, entries: entries, kind: "deposit", amount: "5.50", reason: "Savings", notes: "Test"))
        entries = try context.fetch(FetchDescriptor<Entry>())
        let deposit = try XCTUnwrap(entries.first { $0.kind == "deposit" })
        XCTAssertTrue(store.delete(deposit, context: context, entries: entries))
        store.undo(context, entries: try context.fetch(FetchDescriptor<Entry>()))
        XCTAssertEqual(Ledger.total(try context.fetch(FetchDescriptor<Entry>())), 10550)
    }
}
import SwiftData
