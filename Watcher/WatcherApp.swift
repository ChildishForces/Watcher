import SwiftUI
import SwiftData

@main
struct WatcherApp: App {
    @State private var appState = AppState()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            WatchedRepo.self,
            WorkflowAlert.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.appState, appState)
                .task {
                    appState.startBackgroundPolling(container: sharedModelContainer)
                }
        }
        .modelContainer(sharedModelContainer)

        MenuBarExtra {
            MenuBarView()
                .environment(\.appState, appState)
                .modelContainer(sharedModelContainer)
        } label: {
            Image(systemName: appState.hasFailures
                  ? "exclamationmark.circle.fill"
                  : "eye.fill")
        }
        .menuBarExtraStyle(.window)
    }
}
