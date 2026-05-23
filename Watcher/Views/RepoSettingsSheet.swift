import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct RepoSettingsSheet: View {
    let repo: WatchedRepo
    let service: (any GitHubServiceProtocol)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var nicknameInput = ""
    @State private var iconImageData: Data?
    @State private var avatarImage: NSImage?
    @State private var isIconTargeted = false

    @State private var alerts: [WorkflowAlert] = []
    @State private var showAddAlert = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    alertsSection
                }
                .padding(16)
            }
            .frame(maxHeight: 480)
            Divider()
            footer
        }
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: 600)
        .onAppear {
            nicknameInput = repo.nickname ?? ""
            iconImageData = repo.iconImageData
            loadAlerts()
        }
        .task {
            await loadAvatarImage()
        }
        .sheet(isPresented: $showAddAlert, onDismiss: loadAlerts) {
            AddAlertSheet(repo: repo, service: service, existingAlertWorkflowIds: existingWorkflowIds)
        }
    }

    private var existingWorkflowIds: Set<Int> {
        Set(alerts.map(\.workflowId))
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                // Icon — shows custom override, or GitHub avatar, or placeholder.
                // Accepts drag-and-drop to override.
                Group {
                    if let data = iconImageData, let nsImage = NSImage(data: data) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFill()
                    } else if let avatarImage {
                        Image(nsImage: avatarImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isIconTargeted ? Color.accentColor : .clear, lineWidth: 2)
                )
                .onDrop(of: [.image], isTargeted: $isIconTargeted) { providers in
                    handleDrop(providers)
                }
                .contextMenu {
                    if iconImageData != nil {
                        Button("Remove Custom Icon", role: .destructive) {
                            iconImageData = nil
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    // Editable title — looks like a heading, behaves like a text field
                    TextField(repo.fullName, text: $nicknameInput)
                        .font(.headline)
                        .textFieldStyle(.plain)

                    Text(repo.fullName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Alerts Section

    private var alertsSection: some View {
        VStack(spacing: 8) {
            Text("Alerts")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if alerts.isEmpty {
                Text("No alerts configured.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(spacing: 8) {
                    ForEach(alerts) { alert in
                        alertRow(alert)
                    }
                }
            }

            Button {
                showAddAlert = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 20))
                    Text("Add Alert")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .disabled(service == nil)
        }
    }

    private func alertRow(_ alert: WorkflowAlert) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.workflowName)
                    .lineLimit(1)
                    .font(.body)

                Text(conditionSummary(alert))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                modelContext.delete(alert)
                alerts.removeAll { $0.id == alert.id }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.quaternary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func conditionSummary(_ alert: WorkflowAlert) -> String {
        var conditions: [String] = []
        if alert.onSuccess { conditions.append("Success") }
        if alert.onFailure { conditions.append("Failure") }
        if alert.onCancelled { conditions.append("Cancelled") }
        return conditions.isEmpty ? "None" : conditions.joined(separator: ", ")
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)

            Button("Save") {
                save()
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(16)
    }

    // MARK: - Data

    private func loadAlerts() {
        let owner = repo.owner
        let name = repo.name
        let descriptor = FetchDescriptor<WorkflowAlert>(
            predicate: #Predicate {
                $0.repoOwner == owner && $0.repoName == name
            }
        )
        alerts = (try? modelContext.fetch(descriptor)) ?? []
    }

    private func loadAvatarImage() async {
        // Load the cached GitHub avatar for display in the header
        if let urlString = repo.avatarUrl, let url = URL(string: urlString) {
            if let (data, _) = try? await URLSession.shared.data(from: url) {
                avatarImage = NSImage(data: data)
            }
        }
    }

    private func save() {
        let trimmed = nicknameInput.trimmingCharacters(in: .whitespaces)
        repo.nickname = trimmed.isEmpty ? nil : trimmed
        repo.iconImageData = iconImageData
        try? modelContext.save()
        dismiss()
    }

    // MARK: - Drop Handling

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
            guard let data, let nsImage = NSImage(data: data) else { return }
            // Resize to 128x128 and convert to PNG
            let resized = resizeImage(nsImage, to: NSSize(width: 128, height: 128))
            if let tiffData = resized.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiffData),
               let pngData = bitmap.representation(using: .png, properties: [:]) {
                DispatchQueue.main.async {
                    iconImageData = pngData
                }
            }
        }
        return true
    }

    private func resizeImage(_ image: NSImage, to size: NSSize) -> NSImage {
        let newImage = NSImage(size: size)
        newImage.lockFocus()
        image.draw(
            in: NSRect(origin: .zero, size: size),
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1.0
        )
        newImage.unlockFocus()
        return newImage
    }
}

// MARK: - Add Alert Sheet

private struct AddAlertSheet: View {
    let repo: WatchedRepo
    let service: (any GitHubServiceProtocol)?
    let existingAlertWorkflowIds: Set<Int>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var workflows: [Workflow] = []
    @State private var selectedWorkflow: Workflow?
    @State private var onSuccess = false
    @State private var onFailure = true
    @State private var onCancelled = false
    @State private var isLoading = false

    private var availableWorkflows: [Workflow] {
        workflows.filter { !existingAlertWorkflowIds.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Add Alert")
                .font(.headline)
                .padding(.top, 16)
                .padding(.bottom, 12)

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                if isLoading {
                    ProgressView("Loading workflows...")
                        .frame(maxWidth: .infinity)
                } else if availableWorkflows.isEmpty {
                    Text(workflows.isEmpty ? "No workflows found." : "All workflows already have alerts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                } else {
                    Picker("Workflow", selection: $selectedWorkflow) {
                        Text("Select a workflow...")
                            .tag(nil as Workflow?)
                        ForEach(availableWorkflows) { workflow in
                            Text(workflow.name).tag(workflow as Workflow?)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notify on:")
                            .font(.subheadline)
                            .fontWeight(.medium)

                        Toggle(isOn: $onSuccess) {
                            Label("Success", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }

                        Toggle(isOn: $onFailure) {
                            Label("Failure", systemImage: "xmark.circle.fill")
                                .foregroundStyle(.red)
                        }

                        Toggle(isOn: $onCancelled) {
                            Label("Cancelled", systemImage: "slash.circle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            .padding(20)

            Spacer()

            Divider()

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Add") {
                    addAlert()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selectedWorkflow == nil)
            }
            .padding(16)
        }
        .frame(width: 320, height: 320)
        .task {
            await loadWorkflows()
        }
    }

    private func loadWorkflows() async {
        guard let service else { return }
        isLoading = true
        do {
            workflows = try await service.fetchWorkflows(
                owner: repo.owner, repo: repo.name
            )
        } catch {
            // Failed to load — empty state shown
        }
        isLoading = false
    }

    private func addAlert() {
        guard let workflow = selectedWorkflow else { return }
        let alert = WorkflowAlert(
            repoOwner: repo.owner,
            repoName: repo.name,
            workflowId: workflow.id,
            workflowName: workflow.name
        )
        alert.onSuccess = onSuccess
        alert.onFailure = onFailure
        alert.onCancelled = onCancelled
        modelContext.insert(alert)
        try? modelContext.save()

        Task {
            await NotificationService.shared.requestAuthorization()
        }

        dismiss()
    }
}
