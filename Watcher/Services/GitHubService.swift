import Foundation

// MARK: - Protocol

protocol GitHubServiceProtocol: Sendable {
    func fetchAuthenticatedUser() async throws -> GitHubUser
    func fetchOwnerAvatarUrl(owner: String, repo: String) async throws -> String
    func fetchWorkflows(owner: String, repo: String) async throws -> [Workflow]
    func fetchRuns(owner: String, repo: String, workflowId: Int?, perPage: Int) async throws -> [WorkflowRun]
}

extension GitHubServiceProtocol {
    func fetchRuns(owner: String, repo: String, workflowId: Int? = nil, perPage: Int = 20) async throws -> [WorkflowRun] {
        try await fetchRuns(owner: owner, repo: repo, workflowId: workflowId, perPage: perPage)
    }
}

// MARK: - Errors

enum GitHubError: LocalizedError {
    case unauthorized
    case notFound
    case rateLimited
    case httpError(Int)
    case decodingError(Error)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Invalid or expired token"
        case .notFound: return "Repository not found"
        case .rateLimited: return "API rate limit exceeded"
        case .httpError(let code): return "HTTP error \(code)"
        case .decodingError(let err): return "Decoding error: \(err.localizedDescription)"
        }
    }
}

final class GitHubService: GitHubServiceProtocol {
    private let token: String
    private let session: URLSession
    private let baseURL = URL(string: "https://api.github.com")!
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(token: String, session: URLSession = .shared) {
        self.token = token
        self.session = session
    }

    func fetchAuthenticatedUser() async throws -> GitHubUser {
        let url = URL(string: "https://api.github.com/user")!
        let data = try await performRequest(url: url)
        do {
            return try decoder.decode(GitHubUser.self, from: data)
        } catch {
            throw GitHubError.decodingError(error)
        }
    }

    func fetchOwnerAvatarUrl(owner: String, repo: String) async throws -> String {
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)")!
        let data = try await performRequest(url: url)
        do {
            let response = try decoder.decode(GitHubRepo.self, from: data)
            return response.owner.avatarUrl
        } catch {
            throw GitHubError.decodingError(error)
        }
    }

    func fetchWorkflows(owner: String, repo: String) async throws -> [Workflow] {
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/actions/workflows")!
        let data = try await performRequest(url: url)
        do {
            let response = try decoder.decode(WorkflowsResponse.self, from: data)
            return response.workflows
        } catch {
            throw GitHubError.decodingError(error)
        }
    }

    func fetchRuns(owner: String, repo: String, workflowId: Int? = nil,
                   perPage: Int = 20) async throws -> [WorkflowRun] {
        let basePath: String
        if let workflowId {
            basePath = "https://api.github.com/repos/\(owner)/\(repo)/actions/workflows/\(workflowId)/runs"
        } else {
            basePath = "https://api.github.com/repos/\(owner)/\(repo)/actions/runs"
        }

        var components = URLComponents(string: basePath)!
        components.queryItems = [URLQueryItem(name: "per_page", value: "\(perPage)")]

        let data = try await performRequest(url: components.url!)
        do {
            let response = try decoder.decode(WorkflowRunsResponse.self, from: data)
            return response.workflowRuns
        } catch {
            throw GitHubError.decodingError(error)
        }
    }

    private func performRequest(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.httpError(0)
        }

        switch http.statusCode {
        case 200...299:
            return data
        case 401:
            throw GitHubError.unauthorized
        case 404:
            throw GitHubError.notFound
        case 403:
            if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
                throw GitHubError.rateLimited
            }
            throw GitHubError.httpError(403)
        default:
            throw GitHubError.httpError(http.statusCode)
        }
    }
}

// MARK: - Preview Service

final class PreviewGitHubService: GitHubServiceProtocol {
    func fetchAuthenticatedUser() async throws -> GitHubUser {
        GitHubUser(
            login: "octocat",
            name: "Mona Lisa",
            avatarUrl: "https://avatars.githubusercontent.com/u/583231?v=4",
            htmlUrl: "https://github.com/octocat"
        )
    }

    func fetchOwnerAvatarUrl(owner: String, repo: String) async throws -> String {
        "https://avatars.githubusercontent.com/u/583231?v=4"
    }

    func fetchWorkflows(owner: String, repo: String) async throws -> [Workflow] {
        [
            Workflow(id: 1, name: "CI", path: ".github/workflows/ci.yml", state: "active",
                     htmlUrl: "https://github.com/\(owner)/\(repo)/actions/workflows/ci.yml"),
            Workflow(id: 2, name: "Deploy Production", path: ".github/workflows/deploy.yml", state: "active",
                     htmlUrl: "https://github.com/\(owner)/\(repo)/actions/workflows/deploy.yml"),
            Workflow(id: 3, name: "Lint & Format", path: ".github/workflows/lint.yml", state: "active",
                     htmlUrl: "https://github.com/\(owner)/\(repo)/actions/workflows/lint.yml"),
            Workflow(id: 4, name: "Nightly Tests", path: ".github/workflows/nightly.yml", state: "active",
                     htmlUrl: "https://github.com/\(owner)/\(repo)/actions/workflows/nightly.yml"),
            Workflow(id: 5, name: "Release", path: ".github/workflows/release.yml", state: "disabled_manually",
                     htmlUrl: "https://github.com/\(owner)/\(repo)/actions/workflows/release.yml"),
        ]
    }

    func fetchRuns(owner: String, repo: String, workflowId: Int?, perPage: Int) async throws -> [WorkflowRun] {
        let now = Date()
        switch workflowId {
        case 1: // CI — success
            return [
                makeRun(id: 101, name: "CI", workflowId: 1, runNumber: 142,
                        status: "completed", conclusion: "success",
                        branch: "main", date: now.addingTimeInterval(-300)),
            ]
        case 2: // Deploy — currently running
            return [
                makeRun(id: 201, name: "Deploy Production", workflowId: 2, runNumber: 87,
                        status: "in_progress", conclusion: nil,
                        branch: "main", date: now.addingTimeInterval(-60)),
            ]
        case 3: // Lint — failure
            return [
                makeRun(id: 301, name: "Lint & Format", workflowId: 3, runNumber: 210,
                        status: "completed", conclusion: "failure",
                        branch: "feature/auth", date: now.addingTimeInterval(-600)),
            ]
        case 4: // Nightly — success
            return [
                makeRun(id: 401, name: "Nightly Tests", workflowId: 4, runNumber: 55,
                        status: "completed", conclusion: "success",
                        branch: "main", date: now.addingTimeInterval(-3600)),
            ]
        case 5: // Release — cancelled
            return [
                makeRun(id: 501, name: "Release", workflowId: 5, runNumber: 12,
                        status: "completed", conclusion: "cancelled",
                        branch: "release/1.0", date: now.addingTimeInterval(-7200)),
            ]
        default:
            return []
        }
    }

    private func makeRun(id: Int, name: String, workflowId: Int, runNumber: Int,
                         status: String, conclusion: String?, branch: String, date: Date,
                         durationSeconds: TimeInterval = 180) -> WorkflowRun {
        let actor = RunActor(login: "octocat", avatarUrl: "https://avatars.githubusercontent.com/u/583231?v=4")
        return WorkflowRun(
            id: id, name: name, headBranch: branch, status: status,
            conclusion: conclusion, workflowId: workflowId, runNumber: runNumber,
            createdAt: date, updatedAt: date.addingTimeInterval(durationSeconds),
            runStartedAt: date, htmlUrl: "https://github.com/example/repo/actions/runs/\(id)",
            actor: actor, triggeringActor: nil
        )
    }
}
