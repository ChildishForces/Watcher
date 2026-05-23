import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var repos: [WatchedRepo]
    @Binding var selectedRepo: WatchedRepo?
    let service: any GitHubServiceProtocol

    private var sortedRepos: [WatchedRepo] {
        repos.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    @State private var showAddSheet = false
    @State private var newRepoInput = ""
    @State private var inputError: String?
    @State private var settingsRepo: WatchedRepo?

    var body: some View {
        List(selection: $selectedRepo) {
            ForEach(sortedRepos) { repo in
                RepoRow(repo: repo, service: service)
                    .tag(repo)
                    .contextMenu {
                        Button("Settings…") {
                            settingsRepo = repo
                        }
                        Divider()
                        Button("Remove", role: .destructive) {
                            if selectedRepo == repo {
                                selectedRepo = nil
                            }
                            modelContext.delete(repo)
                        }
                    }
            }

        }
        .navigationTitle("Repositories")
        .toolbar {
            ToolbarItem {
                Button(action: { showAddSheet = true }) {
                    Label("Add Repository", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            addRepoSheet
        }
        .sheet(item: $settingsRepo) { repo in
            RepoSettingsSheet(repo: repo, service: service)
        }
    }

    // MARK: - Add Repo Sheet

    private var addRepoSheet: some View {
        VStack(spacing: 16) {
            Text("Add Repository")
                .font(.headline)

            TextField("owner/repo or GitHub URL", text: $newRepoInput)
                .textFieldStyle(.roundedBorder)
                .frame(width: 300)

            if let inputError {
                Text(inputError)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            HStack {
                Button("Cancel") {
                    newRepoInput = ""
                    inputError = nil
                    showAddSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Add") {
                    addRepo()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newRepoInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
    }

    // MARK: - Actions

    private func parseOwnerRepo(from input: String) -> (owner: String, name: String)? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)

        // Try parsing as a GitHub URL (e.g. https://github.com/owner/repo/...)
        if let url = URL(string: trimmed),
           let host = url.host,
           host.hasSuffix("github.com") {
            let pathComponents = url.pathComponents.filter { $0 != "/" }
            if pathComponents.count >= 2 {
                let owner = pathComponents[0]
                // Strip .git suffix if present
                var name = pathComponents[1]
                if name.hasSuffix(".git") {
                    name = String(name.dropLast(4))
                }
                if !owner.isEmpty && !name.isEmpty {
                    return (owner, name)
                }
            }
        }

        // Try parsing as owner/repo
        let parts = trimmed.split(separator: "/")
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
            return (String(parts[0]), String(parts[1]))
        }

        return nil
    }

    private func addRepo() {
        guard let parsed = parseOwnerRepo(from: newRepoInput) else {
            inputError = "Enter a valid owner/repo or paste a GitHub URL"
            return
        }

        let repo = WatchedRepo(
            owner: parsed.owner,
            name: parsed.name
        )
        modelContext.insert(repo)
        newRepoInput = ""
        inputError = nil
        showAddSheet = false
    }


}

// MARK: - Repo Row

private struct RepoRow: View {
    let repo: WatchedRepo
    let service: any GitHubServiceProtocol

    @State private var avatarImage: NSImage?

    var body: some View {
        HStack(spacing: 8) {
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
            .frame(width: 20, height: 20)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 1) {
                Text(repo.displayName)
                    .lineLimit(1)
                if repo.nickname != nil {
                    Text(repo.fullName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .task(id: repo.owner) {
            // Skip avatar fetch if custom icon is set
            guard repo.iconImageData == nil else { return }
            // Brief delay to avoid mutating view state during NSOutlineView initial layout
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            await loadAvatar()
        }
    }

    private func loadAvatar() async {
        // Use cached avatar URL if available
        if let urlString = repo.avatarUrl, let url = URL(string: urlString) {
            if let image = await downloadImage(from: url) {
                avatarImage = image
                return
            }
        }

        // Fetch from API
        do {
            let urlString = try await service.fetchOwnerAvatarUrl(
                owner: repo.owner,
                repo: repo.name
            )
            repo.avatarUrl = urlString
            if let url = URL(string: urlString) {
                avatarImage = await downloadImage(from: url)
            }
        } catch {
            // Silently fail — the fallback icon is shown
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
