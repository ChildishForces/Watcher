import SwiftUI
import SwiftData

struct MenuBarView: View {
    @Environment(\.appState) private var appState
    @Query private var repos: [WatchedRepo]

    @State private var selectedRepo: WatchedRepo?
    @State private var workflows: [Workflow] = []
    @State private var activeWorkflowIds: Set<Int> = []
    @State private var lastConclusion: [Int: String] = [:]
    @State private var isLoading = false
    @State private var settingsRepo: WatchedRepo?

    private var sortedRepos: [WatchedRepo] {
        repos.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar

            Divider()

            if appState.service == nil {
                noTokenView
            } else {
                mainContent
            }
        }
        .frame(width: 520, height: 380)
        .sheet(item: $settingsRepo) { repo in
            RepoSettingsSheet(repo: repo, service: appState.service)
        }
    }

    // MARK: - Title Bar

    private var titleBar: some View {
        HStack {
          HStack {
            Image(systemName: "eye.fill").renderingMode(.template).font(.system(size: 12))
            Text("Watcher")
              .font(.headline)
          }

            Spacer()

            Button(action: {
                guard let selectedRepo, let service = appState.service else { return }
                Task { await loadWorkflows(repo: selectedRepo, service: service) }
            }) {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .disabled(selectedRepo == nil || isLoading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }

    // MARK: - No Token

    private var noTokenView: some View {
        VStack(spacing: 8) {
            Image(systemName: "key.fill")
                .font(.title)
                .foregroundStyle(.secondary)
            Text("Open Watcher to add a token.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Main Content

    private var mainContent: some View {
        HStack(spacing: 0) {
            repoList
                .frame(width: 180)

            Divider()

            workflowPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Repo List

    private var repoList: some View {
        List(sortedRepos, selection: $selectedRepo) { repo in
            MenuBarRepoRow(repo: repo, service: appState.service)
                .tag(repo)
                .contextMenu {
                    Button("Settings…") {
                        settingsRepo = repo
                    }
                }
        }
        .listStyle(.sidebar)
    }

    // MARK: - Workflow Pane

    private var workflowPane: some View {
        Group {
            if selectedRepo != nil {
                if isLoading && workflows.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if workflows.isEmpty {
                    ContentUnavailableView(
                        "No Workflows",
                        systemImage: "tray",
                        description: Text("This repository has no workflows.")
                    )
                } else {
                    workflowList
                }
            } else {
                ContentUnavailableView(
                    "Select a Repository",
                    systemImage: "sidebar.left",
                    description: Text("Choose a repo to see its workflows.")
                )
            }
        }
        .task(id: selectedRepo?.id) {
            guard let selectedRepo, let service = appState.service else {
                workflows = []
                return
            }
            await loadWorkflows(repo: selectedRepo, service: service)
        }
    }

    // MARK: - Workflow List

    private var workflowList: some View {
        List(workflows) { workflow in
            HStack(spacing: 8) {
                statusIndicator(for: workflow)
                    .frame(width: 20)

                Text(workflow.name)
                    .font(.callout)
                    .lineLimit(1)

                Spacer()
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                if let url = URL(string: workflow.htmlUrl) {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .listStyle(.plain)
        .padding(.vertical, 6)
    }

    // MARK: - Status Indicator

    @ViewBuilder
    private func statusIndicator(for workflow: Workflow) -> some View {
        if activeWorkflowIds.contains(workflow.id) {
            ProgressView()
                .controlSize(.mini)
        } else if let conclusion = lastConclusion[workflow.id] {
            Image(systemName: WorkflowStatus.conclusionIcon(conclusion))
                .foregroundStyle(WorkflowStatus.conclusionColor(conclusion))
        } else {
            Image(systemName: "circle")
                .foregroundStyle(.quaternary)
        }
    }

    // MARK: - Data Loading

    private func loadWorkflows(repo: WatchedRepo, service: any GitHubServiceProtocol) async {
        isLoading = true
        workflows = []
        activeWorkflowIds = []
        lastConclusion = [:]

        do {
            let fetched = try await service.fetchWorkflows(
                owner: repo.owner, repo: repo.name
            )
            workflows = fetched

            await withTaskGroup(of: (Int, [WorkflowRun]).self) { group in
                for workflow in fetched {
                    group.addTask {
                        let runs = (try? await service.fetchRuns(
                            owner: repo.owner,
                            repo: repo.name,
                            workflowId: workflow.id,
                            perPage: 5
                        )) ?? []
                        return (workflow.id, runs)
                    }
                }

                var active = Set<Int>()
                var conclusions = [Int: String]()

                for await (workflowId, runs) in group {
                    for run in runs {
                        if run.conclusion == nil &&
                            (run.status == "in_progress" || run.status == "queued") {
                            active.insert(workflowId)
                        } else if let conclusion = run.conclusion,
                                  conclusions[workflowId] == nil {
                            conclusions[workflowId] = conclusion
                        }
                    }
                }

                activeWorkflowIds = active
                lastConclusion = conclusions
            }
        } catch is CancellationError {
            // ignore
        } catch let error as URLError where error.code == .cancelled {
            // ignore
        } catch {
            // Silently fail in menu bar
        }
        isLoading = false
    }
}

// MARK: - Repo Row

private struct MenuBarRepoRow: View {
    let repo: WatchedRepo
    let service: (any GitHubServiceProtocol)?

    @State private var avatarImage: NSImage?

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let data = repo.iconImageData, let nsImage = NSImage(data: data) {
                    Image(nsImage: nsImage)
                        .resizable()
                } else if let avatarImage {
                    Image(nsImage: avatarImage)
                        .resizable()
                } else {
                    Image(systemName: "shippingbox")
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 16, height: 16)
            .clipShape(RoundedRectangle(cornerRadius: 3))

            Text(repo.displayName)
                .lineLimit(1)
                .font(.callout)
        }
        .task(id: repo.owner) {
            guard repo.iconImageData == nil else { return }
            await loadAvatar()
        }
    }

    private func loadAvatar() async {
        if let urlString = repo.avatarUrl, let url = URL(string: urlString) {
            if let image = await downloadImage(from: url) {
                avatarImage = image
                return
            }
        }

        guard let service else { return }
        do {
            let urlString = try await service.fetchOwnerAvatarUrl(
                owner: repo.owner, repo: repo.name
            )
            repo.avatarUrl = urlString
            if let url = URL(string: urlString) {
                avatarImage = await downloadImage(from: url)
            }
        } catch {
            // Fallback icon shown
        }
    }

    private func downloadImage(from url: URL) async -> NSImage? {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            return NSImage(data: data)
        } catch {
            return nil
        }
    }
}

#Preview("No Token") {
    MenuBarView()
        .environment(\.appState, PreviewAppState(hasToken: false))
        .modelContainer(for: [WatchedRepo.self, WorkflowAlert.self], inMemory: true)
}

#Preview("With Token") {
    MenuBarView()
        .environment(\.appState, PreviewAppState())
        .modelContainer(previewContainer)
}

@MainActor
let previewContainer: ModelContainer = {
    let container = try! ModelContainer(
        for: WatchedRepo.self, WorkflowAlert.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let repos = [
        WatchedRepo(owner: "apple", name: "swift"),
        WatchedRepo(owner: "vapor", name: "vapor"),
        WatchedRepo(owner: "pointfreeco", name: "swift-composable-architecture"),
    ]
    repos[2].nickname = "TCA"
    for repo in repos {
        container.mainContext.insert(repo)
    }
    return container
}()

