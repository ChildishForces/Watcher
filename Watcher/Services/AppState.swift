import Foundation
import SwiftUI
import SwiftData

// MARK: - Protocol

@MainActor
protocol AppStateProtocol: AnyObject, Observable {
    var token: String? { get set }
    var service: (any GitHubServiceProtocol)? { get set }
    var hasFailures: Bool { get set }
    var authMethod: AuthMethod { get }

    func updateToken(_ newToken: String)
    func signOut()
}

// MARK: - Environment Key

private struct AppStateKey: EnvironmentKey {
    static let defaultValue: any AppStateProtocol = AppState()
}

extension EnvironmentValues {
    var appState: any AppStateProtocol {
        get { self[AppStateKey.self] }
        set { self[AppStateKey.self] = newValue }
    }
}

// MARK: - Live App State

@Observable
final class AppState: AppStateProtocol {
    var token: String?
    var service: (any GitHubServiceProtocol)?
    var hasFailures: Bool = false
    var authMethod: AuthMethod { KeychainService.loadAuthMethod() }

    init() {
        if let stored = KeychainService.loadToken() {
            self.token = stored
            self.service = GitHubService(token: stored)
        }
    }

    func updateToken(_ newToken: String) {
        token = newToken
        service = GitHubService(token: newToken)
    }

    func signOut() {
        KeychainService.deleteToken()
        token = nil
        service = nil
        hasFailures = false
    }

    private var pollingTask: Task<Void, Never>?

    /// Poll interval in seconds, stored in UserDefaults. Defaults to 300 (5 minutes).
    static let defaultPollInterval: TimeInterval = 300

    var pollInterval: TimeInterval {
        let stored = UserDefaults.standard.double(forKey: "pollInterval")
        return stored > 0 ? stored : Self.defaultPollInterval
    }

    func startBackgroundPolling(container: ModelContainer) {
        pollingTask?.cancel()
        pollingTask = Task {
            // Initial poll shortly after launch
            try? await Task.sleep(for: .seconds(10))
            await pollAllRepos(container: container)

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(pollInterval))
                await pollAllRepos(container: container)
            }
        }
    }

    @MainActor
    private func pollAllRepos(container: ModelContainer) async {
        guard let service else { return }
        let context = ModelContext(container)

        let repoDescriptor = FetchDescriptor<WatchedRepo>()
        guard let repos = try? context.fetch(repoDescriptor) else { return }

        let alertDescriptor = FetchDescriptor<WorkflowAlert>()
        let alerts = (try? context.fetch(alertDescriptor)) ?? []

        // Index alerts by (owner, name, workflowId) for fast lookup
        var alertIndex: [String: WorkflowAlert] = [:]
        for alert in alerts {
            let key = "\(alert.repoOwner)/\(alert.repoName)/\(alert.workflowId)"
            alertIndex[key] = alert
        }

        var foundFailure = false

        for repo in repos {
            guard let runs = try? await service.fetchRuns(
                owner: repo.owner, repo: repo.name, perPage: 5
            ) else { continue }

            for run in runs {
                // Check for menu bar failure indicator
                if run.conclusion == "failure" {
                    foundFailure = true
                }

                // Check alert conditions
                guard let conclusion = run.conclusion else { continue }
                guard !NotificationService.shared.hasNotified(runId: run.id) else { continue }

                let key = "\(repo.owner)/\(repo.name)/\(run.workflowId)"
                guard let alert = alertIndex[key] else { continue }

                if alert.shouldNotify(for: conclusion) {
                    await NotificationService.shared.sendNotification(
                        workflowName: alert.workflowName,
                        repoFullName: "\(repo.owner)/\(repo.name)",
                        conclusion: conclusion,
                        runNumber: run.runNumber,
                        runId: run.id
                    )
                } else {
                    // Mark as notified even if condition doesn't match,
                    // so we don't re-check this run next cycle
                    NotificationService.shared.markNotified(runId: run.id)
                }
            }
        }

        hasFailures = foundFailure
    }
}

// MARK: - Preview App State

@Observable
final class PreviewAppState: AppStateProtocol {
    var token: String?
    var service: (any GitHubServiceProtocol)?
    var hasFailures: Bool
    var authMethod: AuthMethod { .pat }

    init(hasToken: Bool = true, hasFailures: Bool = false) {
        if hasToken {
            self.token = "preview-token"
            self.service = PreviewGitHubService()
        }
        self.hasFailures = hasFailures
    }

    func updateToken(_ newToken: String) {
        token = newToken
        service = PreviewGitHubService()
    }

    func signOut() {
        token = nil
        service = nil
    }
}
