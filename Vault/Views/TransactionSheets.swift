import SwiftUI
import SwiftData

struct MoneyForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let kind: String
    let entries: [Entry]
    let store: VaultStore
    var editing: Entry? = nil
    @State private var amount = ""
    @State private var reason = ""
    @State private var notes = ""
    @State private var confirm = false
    @State private var error: String?
    private enum Field: Hashable { case amount, reason, notes }
    @FocusState private var focusedField: Field?
    var title: String { editing != nil ? "Edit Transaction" : kind == "opening" ? "Welcome to Vault" : kind == "deposit" ? "Add Money" : "Remove Money" }
    var body: some View {
        NavigationStack {
            ScrollView { VStack(alignment: .leading, spacing: 24) {
                if kind == "opening" { Text("How much money do you currently have saved?").font(.title2.bold()); Text("Your opening balance is the starting point of your personal savings ledger.").foregroundStyle(.secondary) }
                VStack(alignment: .leading) { Text("Amount (USD)").font(.subheadline.bold()); TextField("0.00", text: $amount).keyboardType(.decimalPad).focused($focusedField, equals: .amount).submitLabel(.done).padding().background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)) }
                if kind != "opening" { VStack(alignment: .leading) { Text("Reason").font(.subheadline.bold()); TextField(kind == "deposit" ? "e.g. Monthly savings" : "e.g. Shopping", text: $reason).focused($focusedField, equals: .reason).submitLabel(.done).padding().background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)) } }
                VStack(alignment: .leading) { Text("Notes (optional)").font(.subheadline.bold()); TextField("Add more details…", text: $notes, axis: .vertical).focused($focusedField, equals: .notes).submitLabel(.done).lineLimit(3...6).padding().background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)) }
                Button { focusedField = nil; if let editing, (try? Money.parse(amount)) != editing.cents { confirm = true } else { save() } } label: { Text(editing != nil ? "Save Changes" : kind == "opening" ? "Create My Vault" : kind == "deposit" ? "Add to Savings" : "Withdraw Money").bold().frame(maxWidth: .infinity).padding(20).background(navy, in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(.white) }
            }.padding(24)
                .frame(maxWidth: .infinity)
                .background {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { focusedField = nil }
                }
            }
            .background {
                Color(uiColor: .systemBackground).contentShape(Rectangle())
                    .onTapGesture { focusedField = nil }
            }
            .onSubmit { focusedField = nil }
            .scrollDismissesKeyboard(.interactively).navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { if kind != "opening" { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }; ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focusedField = nil } } }
        }.onAppear { if let editing { amount = Money.input(editing.cents); reason = editing.reason; notes = editing.notes } }
        .confirmationDialog("Correct this amount? All later balances will be recalculated.", isPresented: $confirm, titleVisibility: .visible) { Button("Confirm correction") { save() } }
        .alert("Unable to save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
    private func save() { if store.save(context, entries: entries, editing: editing, kind: kind, amount: amount, reason: kind == "opening" ? "Opening balance" : reason, notes: notes) { dismiss() } else { error = store.error; store.error = nil } }
}
struct Details: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let entry: Entry
    let entries: [Entry]
    let store: VaultStore
    @State private var edit = false
    @State private var deleting = false
    @State private var error: String?
    var body: some View {
        NavigationStack { ScrollView { VStack(spacing: 24) {
            Image(systemName: entry.kind == "withdrawal" ? "arrow.up.right" : "arrow.down.left").font(.largeTitle).foregroundStyle(entry.kind == "withdrawal" ? .red : .green).padding(.top, 24)
            Text((entry.kind == "withdrawal" ? "−" : "+") + Money.format(entry.cents)).font(.system(size: 40, weight: .bold)).foregroundStyle(entry.kind == "withdrawal" ? .red : .green)
            Label("Completed", systemImage: "checkmark").foregroundStyle(.secondary).padding(.bottom, 20)
            let after = (try? Ledger.balances(entries)[entry.id]) ?? 0
            VStack(spacing: 0) {
                row("Status", "Completed"); row("Type", entry.kind.capitalized); row("Reason", entry.reason)
                row("Notes", entry.notes.isEmpty ? "—" : entry.notes)
                row("Date", entry.timestamp.formatted(date: .long, time: .omitted)); row("Time", entry.timestamp.formatted(date: .omitted, time: .standard)); row("Transaction ID", entry.reference)
                row("Balance before", Money.format(after - entry.signed)); row("Balance after", Money.format(after))
            }
            Button("Edit Transaction") { edit = true }.buttonStyle(.bordered).controlSize(.large)
            if entry.kind != "opening" { Button("Delete Transaction", role: .destructive) { deleting = true } }
            Button { dismiss() } label: { Text("Done").bold().frame(maxWidth: .infinity).padding(20).foregroundStyle(.white).background(navy, in: RoundedRectangle(cornerRadius: 16)) }
        }.padding(24) }.navigationTitle("Transaction Details").navigationBarTitleDisplayMode(.inline).toolbar { Button("Close") { dismiss() } } }
        .sheet(isPresented: $edit) { MoneyForm(kind: entry.kind, entries: entries, store: store, editing: entry) }
        .confirmationDialog("Delete this transaction? Later balances will be recalculated.", isPresented: $deleting, titleVisibility: .visible) { Button("Delete Transaction", role: .destructive) { if store.delete(entry, context: context, entries: entries) { dismiss() } else { error = store.error; store.error = nil } } }
        .alert("Cannot delete", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
    private func row(_ title: String, _ value: String) -> some View { VStack { HStack(alignment: .top) { Text(title).foregroundStyle(.secondary); Spacer(); Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing).textSelection(.enabled) }; Divider() }.font(.subheadline).padding(.vertical, 10) }
}
