import Foundation

// MARK: - Workflows

struct WorkflowsResponse: Codable {
    let totalCount: Int
    let workflows: [Workflow]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case workflows
    }
}

struct Workflow: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let path: String
    let state: String
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case id, name, path, state
        case htmlUrl = "html_url"
    }
}

// MARK: - Workflow Runs

struct WorkflowRunsResponse: Codable {
    let totalCount: Int
    let workflowRuns: [WorkflowRun]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case workflowRuns = "workflow_runs"
    }
}

struct RunActor: Codable, Hashable {
    let login: String
    let avatarUrl: String

    enum CodingKeys: String, CodingKey {
        case login
        case avatarUrl = "avatar_url"
    }
}

struct WorkflowRun: Codable, Identifiable {
    let id: Int
    let name: String
    let headBranch: String?
    let status: String?
    let conclusion: String?
    let workflowId: Int
    let runNumber: Int
    let createdAt: Date
    let updatedAt: Date
    let runStartedAt: Date?
    let htmlUrl: String
    let actor: RunActor?
    let triggeringActor: RunActor?

    enum CodingKeys: String, CodingKey {
        case id, name, status, conclusion, actor
        case headBranch = "head_branch"
        case workflowId = "workflow_id"
        case runNumber = "run_number"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case runStartedAt = "run_started_at"
        case htmlUrl = "html_url"
        case triggeringActor = "triggering_actor"
    }

    /// The user who initiated this run (triggering actor preferred over actor).
    var initiator: RunActor? {
        triggeringActor ?? actor
    }

    /// Duration of the run from start to last update.
    var duration: TimeInterval? {
        let start = runStartedAt ?? createdAt
        guard conclusion != nil else { return nil }
        return updatedAt.timeIntervalSince(start)
    }

    var statusLabel: String {
        if let conclusion {
            switch conclusion {
            case "success": return "Passed"
            case "failure": return "Failed"
            case "cancelled": return "Cancelled"
            case "skipped": return "Skipped"
            case "timed_out": return "Timed Out"
            case "action_required": return "Action Required"
            case "stale": return "Stale"
            case "neutral": return "Neutral"
            case "startup_failure": return "Startup Failure"
            default: return conclusion.capitalized
            }
        }
        switch status {
        case "in_progress": return "Running"
        case "queued": return "Queued"
        case "waiting": return "Waiting"
        case "pending": return "Pending"
        case "requested": return "Requested"
        default: return status?.capitalized ?? "Unknown"
        }
    }
}

// MARK: - Owner (for avatar)

struct GitHubOwner: Codable {
    let avatarUrl: String

    enum CodingKeys: String, CodingKey {
        case avatarUrl = "avatar_url"
    }
}

struct GitHubRepo: Codable {
    let owner: GitHubOwner
}

// MARK: - Authenticated User

struct GitHubUser: Codable {
    let login: String
    let name: String?
    let avatarUrl: String
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case login, name
        case avatarUrl = "avatar_url"
        case htmlUrl = "html_url"
    }
}
