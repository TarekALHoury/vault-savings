import SwiftUI
import SwiftData

@main struct VaultApp: App {
    private let container: ModelContainer?
    private let failure: String?
    init() {
        do { container = try ModelContainer(for: Entry.self); failure = nil }
        catch { container = nil; failure = error.localizedDescription }
    }
    var body: some Scene {
        WindowGroup {
            if let container { Dashboard().modelContainer(container) }
            else { ContentUnavailableView("Unable to open your vault", systemImage: "externaldrive.badge.exclamationmark", description: Text(failure ?? "Please reopen the app.")) }
        }
    }
}
