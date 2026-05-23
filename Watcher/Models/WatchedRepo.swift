import Foundation
import SwiftData

@Model
final class WatchedRepo {
    var owner: String
    var name: String
    var nickname: String? = nil
    var avatarUrl: String? = nil
    @Attribute(.externalStorage) var iconImageData: Data? = nil
    var addedAt: Date
    var favouriteWorkflowIds: [Int] = []

    var fullName: String { "\(owner)/\(name)" }
    var displayName: String { nickname ?? fullName }

    init(owner: String, name: String) {
        self.owner = owner
        self.name = name
        self.nickname = nil
        self.avatarUrl = nil
        self.iconImageData = nil
        self.addedAt = Date()
        self.favouriteWorkflowIds = []
    }

    func isWorkflowFavourite(_ workflowId: Int) -> Bool {
        favouriteWorkflowIds.contains(workflowId)
    }

    func toggleWorkflowFavourite(_ workflowId: Int) {
        if let index = favouriteWorkflowIds.firstIndex(of: workflowId) {
            favouriteWorkflowIds.remove(at: index)
        } else {
            favouriteWorkflowIds.append(workflowId)
        }
    }
}
