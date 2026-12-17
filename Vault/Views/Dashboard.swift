import SwiftUI
import SwiftData

let navy = Color(red: 0.10, green: 0.15, blue: 0.26)
struct Dashboard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Entry.timestamp, order: .reverse) private var entries: [Entry]
    @State private var store = VaultStore()
    @AppStorage("hiddenBalance") private var hidden = false
    @AppStorage("darkMode") private var dark = false
    @State private var sheet: String?
    @State private var selected: Entry?
    @State private var type = "all"
    @State private var period = "1D"
    @State private var search = ""
    @State private var searching = false
    @State private var start = Calendar.current.date(byAdding: .month, value: -1, to: .now)!
    @State private var end = Date.now
    @State private var exportURL: URL?
    private var filtered: [Entry] {
        entries.filter { e in
            let days = ["1D": 1, "1W": 7, "1M": 30, "3M": 90][period]
            let cutoff = days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
            let inDate = period == "Custom" ? e.timestamp >= Calendar.current.startOfDay(for: start) && e.timestamp < Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: end))! : cutoff.map { e.timestamp >= $0 } ?? true
            return (type == "all" || e.kind == type) && inDate && (search.isEmpty || [e.reason, e.notes, e.reference].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) { (Text("Vault") + Text(".").foregroundColor(.green)).font(.system(size: 34, weight: .bold, design: .rounded)); Text("Your money. Your future.").foregroundStyle(.secondary) }
                    Spacer()
                    Button { dark.toggle() } label: { Image(systemName: dark ? "sun.max" : "moon.circle").font(.title2).padding(14).background(.background, in: Circle()) }.accessibilityLabel("Toggle appearance")
                }
                VStack(alignment: .leading, spacing: 26) {
                    HStack { Text("TOTAL SAVINGS").font(.caption.weight(.semibold)).tracking(2); Spacer(); Button { hidden.toggle() } label: { Image(systemName: hidden ? "eye.slash" : "wallet.bifold") }.accessibilityLabel(hidden ? "Show balance" : "Hide balance") }
                    Text(hidden ? "••••••" : Money.format(Ledger.total(entries))).font(.system(size: 44, weight: .bold)).minimumScaleFactor(0.45).lineLimit(1).contentTransition(.numericText())
                    Label("Your personal savings wallet", systemImage: "circle.fill").font(.subheadline).foregroundStyle(.mint)
                }.padding(26).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).background(navy.gradient, in: RoundedRectangle(cornerRadius: 26))
                HStack(spacing: 12) {
                    action("Add Money", symbol: "plus", color: .green, kind: "deposit")
                    action("Remove Money", symbol: "minus", color: .red, kind: "withdrawal")
                }
                HStack { Text("Activity / Transactions").font(.title3.bold()); Spacer(); Text("\(filtered.count) records").font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Button { sheet = "filter" } label: { Label(type == "all" ? "Filter" : "Filtered", systemImage: "line.3.horizontal.decrease") }
                    Spacer()
                    Button { do { exportURL = try store.export(filtered, all: entries); sheet = "export" } catch { store.error = error.localizedDescription } } label: { Label("Export", systemImage: "square.and.arrow.up") }
                    Spacer()
                    Button { searching.toggle(); if !searching { search = "" } } label: { Label("Browse", systemImage: "magnifyingglass") }
                }.font(.subheadline).padding(16).background(.background, in: RoundedRectangle(cornerRadius: 16))
                ScrollView(.horizontal, showsIndicators: false) { HStack { ForEach(["1D", "1W", "1M", "3M", "Custom", "All"], id: \.self) { p in Button(p) { period = p }.padding(.horizontal, 17).padding(.vertical, 12).background(period == p ? navy : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule()).foregroundStyle(period == p ? .white : .primary) } } }
                if period == "Custom" { VStack { DatePicker("From", selection: $start, in: ...end, displayedComponents: .date); DatePicker("Through", selection: $end, in: start..., displayedComponents: .date) }.font(.subheadline) }
                if searching { TextField("Search reasons, notes, IDs…", text: $search).textFieldStyle(.roundedBorder).accessibilityLabel("Search transactions") }
                if filtered.isEmpty { ContentUnavailableView(search.isEmpty ? "A fresh start" : "No matches", systemImage: "tray", description: Text("Your transactions will appear here. Try adding savings or adjusting your filters.")) }
                let groups = Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.timestamp) }
                let balances = (try? Ledger.balances(entries)) ?? [:]
                ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(day.formatted(date: .long, time: .omitted)).font(.subheadline).foregroundStyle(.secondary)
                        VStack(spacing: 0) { ForEach(groups[day] ?? []) { entry in
                            Button { selected = entry } label: { TransactionRow(entry: entry, balance: balances[entry.id] ?? 0, hidden: hidden) }.buttonStyle(.plain)
                            if entry.id != groups[day]?.last?.id { Divider().padding(.horizontal, 16) }
                        } }.background(.background, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(Color(uiColor: .systemGroupedBackground)).preferredColorScheme(dark ? .dark : .light)
        .animation(.smooth, value: entries.count)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { period = "1D" }
        }
        .safeAreaInset(edge: .bottom) { if let notice = store.notice { HStack { Text(notice); Spacer(); if store.deleted != nil { Button("Undo") { store.undo(context, entries: entries) } }; Button { store.notice = nil } label: { Image(systemName: "xmark") }.accessibilityLabel("Dismiss confirmation") }.font(.subheadline).padding().background(.regularMaterial) } }
        .sheet(isPresented: Binding(get: { entries.isEmpty }, set: { _ in })) { MoneyForm(kind: "opening", entries: entries, store: store).interactiveDismissDisabled() }
        .sheet(item: $selected) { entry in Details(entry: entry, entries: entries, store: store) }
        .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) {
            if sheet == "filter" { NavigationStack { VStack(spacing: 14) { ForEach([("all", "All transactions"), ("deposit", "Deposits only"), ("withdrawal", "Withdrawals only"), ("opening", "Opening balance")], id: \.0) { value, title in Button { type = value; sheet = nil } label: { Text(title).frame(maxWidth: .infinity).padding().background(type == value ? navy : Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(type == value ? .white : .primary) } }; Spacer() }.padding().navigationTitle("Filter Transactions").navigationBarTitleDisplayMode(.inline).toolbar { Button("Close") { sheet = nil } } }.presentationDetents([.medium]) }
            else if sheet == "export", let exportURL { ShareSheet(url: exportURL) }
            else { MoneyForm(kind: sheet ?? "deposit", entries: entries, store: store) }
        }
        .alert("Couldn’t update your vault", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
    }
    @ScaledMetric(relativeTo: .title3) private var actionIconSize = 40
    private func action(_ title: String, symbol: String, color: Color, kind: String) -> some View {
        Button { sheet = kind } label: { HStack { Image(systemName: symbol).font(.title3.bold()).foregroundStyle(color).frame(width: actionIconSize, height: actionIconSize, alignment: .center).background(color.opacity(0.1), in: Circle()); Text(title).font(.subheadline.bold()).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity).padding(.vertical, 16).background(.background, in: RoundedRectangle(cornerRadius: 20)).contentShape(RoundedRectangle(cornerRadius: 20)) }.buttonStyle(.plain)
    }
}
struct TransactionRow: View {
    let entry: Entry; let balance: Int64; let hidden: Bool
    var body: some View { HStack(spacing: 12) {
        Image(systemName: entry.kind == "withdrawal" ? "arrow.up.right" : "arrow.down.left").font(.title2).foregroundStyle(entry.kind == "withdrawal" ? .red : .green).frame(width: 42, height: 46).background((entry.kind == "withdrawal" ? Color.red : .green).opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
        VStack(alignment: .leading, spacing: 7) { Text(entry.reason).font(.subheadline.bold()).lineLimit(2); Text(entry.timestamp.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary) }
        Spacer(minLength: 4)
        VStack(alignment: .trailing, spacing: 7) { Text(hidden ? "••••" : (entry.kind == "withdrawal" ? "−" : "+") + Money.format(entry.cents)).font(.subheadline.bold()).foregroundStyle(entry.kind == "withdrawal" ? .red : .green); Text(hidden ? "••••" : Money.format(balance)).font(.caption).foregroundStyle(.secondary) }
        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
    }.padding(16) }
}
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#Preview { Dashboard().modelContainer(PreviewData.container) }
@MainActor enum PreviewData {
    static var container: ModelContainer {
        let c = try! ModelContainer(for: Entry.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        c.mainContext.insert(Entry(timestamp: .now.addingTimeInterval(-86400), cents: 235000, kind: "opening", reason: "Opening balance"))
        c.mainContext.insert(Entry(cents: 10000, kind: "deposit", reason: "Monthly Savings", notes: "Put money aside for this month"))
        return c
    }
}
