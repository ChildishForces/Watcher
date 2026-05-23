import SwiftUI
import SwiftData

struct RunListView: View {
    let repo: WatchedRepo
    let workflow: Workflow
    let service: any GitHubServiceProtocol

    @State private var cache: [Int: [WorkflowRun]] = [:]
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var refreshId = UUID()

    private var runs: [WorkflowRun] {
        cache[workflow.id] ?? []
    }

    private var hasCache: Bool {
        cache[workflow.id] != nil
    }

    var body: some View {
        Group {
            if isLoading && !hasCache {
                ProgressView("Loading runs...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, !hasCache {
                ContentUnavailableView {
                    Label("Error", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                }
            } else if runs.isEmpty && hasCache {
                ContentUnavailableView(
                    "No Runs",
                    systemImage: "tray",
                    description: Text("No recent runs for this workflow.")
                )
            } else if !hasCache {
                ProgressView("Loading runs...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(runs) { run in
                    RunRow(run: run)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let url = URL(string: run.htmlUrl) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                }
                .overlay(alignment: .topTrailing) {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .padding(8)
                    }
                }
            }
        }
        .navigationTitle(workflow.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: {
                    refreshId = UUID()
                }) {
                    Label("Refresh Runs", systemImage: "arrow.clockwise")
                }
                .disabled(isLoading)
            }
        }
        .task(id: RefreshKey(workflowId: workflow.id, refreshId: refreshId)) {
            await loadRuns()
        }
        .task {
            // Auto-refresh every 60 seconds
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { break }
                await loadRuns()
            }
        }
    }

    private func loadRuns() async {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await service.fetchRuns(
                owner: repo.owner,
                repo: repo.name,
                workflowId: workflow.id
            )
            cache[workflow.id] = result
        } catch is CancellationError {
            // Task was cancelled (e.g. user switched workflow) — ignore
        } catch let error as URLError where error.code == .cancelled {
            // URLSession request cancelled — ignore
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

private struct RefreshKey: Equatable {
    let workflowId: Int
    let refreshId: UUID
}

// MARK: - Run Row

private struct RunRow: View {
    let run: WorkflowRun

    private var isActive: Bool {
        run.conclusion == nil && (run.status == "in_progress" || run.status == "queued")
    }

    var body: some View {
        HStack(spacing: 10) {
            StatusIcon(systemName: statusIcon, color: statusColor, isActive: isActive)
                .font(.title3)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text("#\(run.runNumber) \(run.name)")
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if let branch = run.headBranch {
                        Label(branch, systemImage: "arrow.triangle.branch")
                    }

                    Label {
                        Text(run.createdAt, format: .relative(presentation: .named))
                    } icon: {
                        Image(systemName: "calendar")
                    }

                    if let duration = run.duration {
                        Label(formattedDuration(duration), systemImage: "clock")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            if let initiator = run.initiator {
                Text("@\(initiator.login)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(run.statusLabel)
                .font(.caption)
                .fontWeight(.medium)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(statusColor.opacity(0.15))
                .foregroundStyle(statusColor)
                .clipShape(Capsule())
        }
        .padding(.vertical, 2)
    }

    private func formattedDuration(_ interval: TimeInterval) -> String {
        let seconds = Int(interval)
        if seconds < 60 {
            return "\(seconds)s"
        }
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        if minutes < 60 {
            return remainingSeconds > 0 ? "\(minutes)m \(remainingSeconds)s" : "\(minutes)m"
        }
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        return remainingMinutes > 0 ? "\(hours)h \(remainingMinutes)m" : "\(hours)h"
    }

    private var statusIcon: String {
        switch run.conclusion {
        case "success": return "checkmark.circle.fill"
        case "failure": return "xmark.circle.fill"
        case "cancelled": return "slash.circle.fill"
        case "skipped": return "arrow.right.circle.fill"
        default:
            switch run.status {
            case "in_progress": return "circle.dotted"
            case "queued": return "clock.fill"
            default: return "questionmark.circle"
            }
        }
    }

    private var statusColor: Color {
        switch run.conclusion {
        case "success": return .green
        case "failure": return .red
        case "cancelled": return .orange
        case "skipped": return .gray
        default:
            switch run.status {
            case "in_progress": return .yellow
            case "queued": return .blue
            default: return .secondary
            }
        }
    }
}

// MARK: - Status Icon

private struct StatusIcon: View {
    let systemName: String
    let color: Color
    let isActive: Bool

    var body: some View {
        if isActive {
            ProgressView()
                .controlSize(.small)
        } else {
            Image(systemName: systemName)
                .foregroundStyle(color)
        }
    }
}

#Preview {
    let repo = WatchedRepo(owner: "apple", name: "swift")
    let workflow = Workflow(
        id: 1, name: "CI", path: ".github/workflows/ci.yml", state: "active",
        htmlUrl: "https://github.com/apple/swift/actions/workflows/ci.yml"
    )

    RunListView(repo: repo, workflow: workflow, service: PreviewGitHubService())
        .modelContainer(for: WatchedRepo.self, inMemory: true)
}
