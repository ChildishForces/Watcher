import Foundation
import SwiftData

@Model
final class WorkflowAlert {
    var repoOwner: String
    var repoName: String
    var workflowId: Int
    var workflowName: String
    var onSuccess: Bool = false
    var onFailure: Bool = true
    var onCancelled: Bool = false

    init(repoOwner: String, repoName: String, workflowId: Int, workflowName: String) {
        self.repoOwner = repoOwner
        self.repoName = repoName
        self.workflowId = workflowId
        self.workflowName = workflowName
    }

    /// Whether any alert condition is enabled
    var hasActiveConditions: Bool {
        onSuccess || onFailure || onCancelled
    }

    /// Check if the given conclusion should trigger a notification
    func shouldNotify(for conclusion: String) -> Bool {
        switch conclusion {
        case "success": return onSuccess
        case "failure": return onFailure
        case "cancelled": return onCancelled
        default: return false
        }
    }
}
