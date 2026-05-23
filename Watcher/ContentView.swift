import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.appState) private var appState
    @State private var selectedRepo: WatchedRepo?
    @State private var selectedWorkflow: Workflow?
    @State private var showSettings = false
    @State private var showDeviceFlow = false

    var body: some View {
        Group {
            if let service = appState.service {
                NavigationSplitView {
                    SidebarView(selectedRepo: $selectedRepo, service: service)
                        .navigationSplitViewColumnWidth(min: 180, ideal: 220)
                } content: {
                    if let selectedRepo {
                        WorkflowListView(
                            repo: selectedRepo,
                            service: service,
                            selectedWorkflow: $selectedWorkflow
                        )
                    } else {
                        ContentUnavailableView(
                            "Select a Repository",
                            systemImage: "folder",
                            description: Text("Choose a repository from the sidebar to view its workflows.")
                        )
                    }
                } detail: {
                    if let selectedRepo, let selectedWorkflow {
                        RunListView(
                            repo: selectedRepo,
                            workflow: selectedWorkflow,
                            service: service
                        )
                    } else {
                        ContentUnavailableView(
                            "Select a Workflow",
                            systemImage: "gearshape",
                            description: Text("Choose a workflow to view its runs.")
                        )
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: { showSettings = true }) {
                            Label("Settings", systemImage: "gearshape.fill")
                        }
                    }
                }
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)

                    Text("Welcome to Watcher")
                        .font(.title2)

                    Text("Sign in to monitor your GitHub Actions workflows.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)

                    VStack(spacing: 10) {
                        Button {
                            showDeviceFlow = true
                        } label: {
                            Label("Sign in with GitHub", systemImage: "person.badge.key.fill")
                                .frame(maxWidth: 200)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        Button("Use Personal Access Token") {
                            showSettings = true
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView { newToken in
                appState.updateToken(newToken)
            }
        }
        .sheet(isPresented: $showDeviceFlow) {
            DeviceFlowView { token in
                try? KeychainService.saveToken(token)
                KeychainService.saveAuthMethod(.oauth)
                appState.updateToken(token)
                showDeviceFlow = false
            } onCancel: {
                showDeviceFlow = false
            }
        }
        .onChange(of: selectedRepo) { _, _ in
            selectedWorkflow = nil
        }
    }
}

#Preview {
    ContentView()
        .environment(\.appState, PreviewAppState())
        .modelContainer(for: WatchedRepo.self, inMemory: true)
}
