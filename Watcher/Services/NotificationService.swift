import Foundation
import UserNotifications

final class NotificationService: @unchecked Sendable {
    static let shared = NotificationService()

    private var notifiedRunIds: Set<Int> = []
    private let lock = NSLock()

    private init() {}

    // MARK: - Authorization

    func requestAuthorization() async {
        do {
            try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        } catch {
            // User denied or error — nothing to do
        }
    }

    // MARK: - Deduplication

    func hasNotified(runId: Int) -> Bool {
        lock.withLock { notifiedRunIds.contains(runId) }
    }

    func markNotified(runId: Int) {
        lock.withLock { _ = notifiedRunIds.insert(runId) }
    }

    // MARK: - Send Notification

    func sendNotification(
        workflowName: String,
        repoFullName: String,
        conclusion: String,
        runNumber: Int,
        runId: Int
    ) async {
        let content = UNMutableNotificationContent()

        let emoji: String
        switch conclusion {
        case "success": emoji = "✅"
        case "failure": emoji = "❌"
        case "cancelled": emoji = "⚠️"
        default: emoji = "ℹ️"
        }

        content.title = "\(emoji) \(workflowName) — \(conclusion.capitalized)"
        content.body = "\(repoFullName) · Run #\(runNumber)"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: 1,
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: "workflow-run-\(runId)",
            content: content,
            trigger: trigger
        )

        do {
            try await UNUserNotificationCenter.current().add(request)
            markNotified(runId: runId)
        } catch {
            // Notification delivery failed
        }
    }
}
