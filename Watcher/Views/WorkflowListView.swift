import SwiftUI
import SwiftData

struct WorkflowListView: View {
    let repo: WatchedRepo
    let service: any GitHubServiceProtocol
    @Binding var selectedWorkflow: Workflow?

    @State private var workflows: [Workflow] = []
    @State private var activeWorkflowIds: Set<Int> = []
    @State private var lastConclusion: [Int: String] = [:]
    @State private var isLoading = false
    @State private var isLoadingStatuses = false
    @State private var errorMessage: String?

    private var favouriteWorkflows: [Workflow] {
        workflows.filter { repo.isWorkflowFavourite($0.id) }
    }

    private var otherWorkflows: [Workflow] {
        workflows.filter { !repo.isWorkflowFavourite($0.id) }
    }

    var body: some View {
        Group {
            if isLoading && workflows.isEmpty {
                ProgressView("Loading workflows...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Error", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                }
            } else if workflows.isEmpty {
                ContentUnavailableView(
                    "No Workflows",
                    systemImage: "tray",
                    description: Text("This repository has no workflows.")
                )
            } else {
                List(selection: $selectedWorkflow) {
                    if !favouriteWorkflows.isEmpty {
                        sectionHeader("Favourites")
                        ForEach(favouriteWorkflows) { workflow in
                            workflowRow(workflow)
                        }
                        sectionHeader("Other")
                        ForEach(otherWorkflows) { workflow in
                            workflowRow(workflow)
                        }
                    } else {
                        ForEach(otherWorkflows) { workflow in
                            workflowRow(workflow)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(repo.displayName)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { Task { await loadWorkflows() } }) {
                    Label("Refresh Workflows", systemImage: "arrow.clockwise")
                }
                .disabled(isLoading)
            }
        }
        .task(id: repo.id) {
            await loadWorkflows()
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .listRowSeparator(.hidden)
            .padding(.top, 8)
    }

    private func workflowRow(_ workflow: Workflow) -> some View {
        HStack(spacing: 10) {
            Image(systemName: workflowIcon(workflow))
                .foregroundStyle(iconColor(for: workflow))
                .font(.title3)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(workflow.name)
                    .font(.headline)
                    .lineLimit(1)

                Text(workflow.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if activeWorkflowIds.contains(workflow.id) {
                ProgressView()
                    .controlSize(.small)
            } else if let conclusion = lastConclusion[workflow.id] {
                Image(systemName: WorkflowStatus.conclusionIcon(conclusion))
                    .foregroundStyle(WorkflowStatus.conclusionColor(conclusion))
            } else if isLoadingStatuses {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
        .tag(workflow)
        .contextMenu {
            Button {
                repo.toggleWorkflowFavourite(workflow.id)
            } label: {
                if repo.isWorkflowFavourite(workflow.id) {
                    Label("Remove from Favourites", systemImage: "star.slash")
                } else {
                    Label("Add to Favourites", systemImage: "star")
                }
            }
        }
    }

    private func loadWorkflows() async {
        isLoading = true
        errorMessage = nil
        do {
            let w = try await service.fetchWorkflows(
                owner: repo.owner,
                repo: repo.name
            )
            workflows = w

            // Fetch latest runs per workflow in parallel
            isLoadingStatuses = true
            await withTaskGroup(of: (Int, [WorkflowRun]).self) { group in
                for workflow in w {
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
                        if run.conclusion == nil && (run.status == "in_progress" || run.status == "queued") {
                            active.insert(workflowId)
                        } else if let conclusion = run.conclusion, conclusions[workflowId] == nil {
                            conclusions[workflowId] = conclusion
                        }
                    }
                }

                activeWorkflowIds = active
                lastConclusion = conclusions
            }
            isLoadingStatuses = false
        } catch is CancellationError {
            // Task was cancelled (e.g. user switched repo) — ignore
        } catch let error as URLError where error.code == .cancelled {
            // URLSession request cancelled — ignore
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func workflowIcon(_ workflow: Workflow) -> String {
        if repo.isWorkflowFavourite(workflow.id) {
            return "star.fill"
        }
        return workflow.state == "active" ? "list.triangle" : "gearshape.slash"
    }

    private func iconColor(for workflow: Workflow) -> Color {
        if repo.isWorkflowFavourite(workflow.id) {
            return .yellow
        }
        return workflow.state == "active" ? .secondary : .gray
    }

}

// MARK: - Shared Workflow Status Helpers

enum WorkflowStatus {
    static func conclusionColor(_ conclusion: String) -> Color {
        switch conclusion {
        case "success": return .green
        case "failure": return .red
        case "cancelled": return .orange
        case "skipped": return .gray
        default: return .secondary
        }
    }

    static func conclusionIcon(_ conclusion: String) -> String {
        switch conclusion {
        case "success": return "checkmark.circle.fill"
        case "failure": return "xmark.circle.fill"
        case "cancelled": return "slash.circle.fill"
        case "skipped": return "arrow.right.circle.fill"
        default: return "questionmark.circle"
        }
    }
}

#Preview {
    @Previewable @State var selected: Workflow? = nil
    let repo = WatchedRepo(owner: "apple", name: "swift")

    WorkflowListView(
        repo: repo,
        service: PreviewGitHubService(),
        selectedWorkflow: $selected
    )
    .modelContainer(for: [WatchedRepo.self, WorkflowAlert.self], inMemory: true)
}
