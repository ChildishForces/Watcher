import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appState) private var appState
    var onSave: (String) -> Void

    @State private var isEditing = false
    @State private var showDeviceFlow = false
    @State private var tokenInput = ""
    @State private var showToken = false
    @State private var errorMessage: String?

    @State private var user: GitHubUser?
    @State private var avatarImage: NSImage?
    @State private var isLoadingProfile = false

    @AppStorage("pollInterval") private var pollInterval: TimeInterval = AppState.defaultPollInterval

    private var hasExistingToken: Bool {
        KeychainService.loadToken() != nil
    }

    private var authMethodLabel: String {
        switch KeychainService.loadAuthMethod() {
        case .oauth: return "Signed in via GitHub OAuth"
        case .pat: return "Using Personal Access Token"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if isEditing || !hasExistingToken {
                tokenEditor
            } else {
                profileView
            }
        }
        .frame(width: 420)
        .frame(minHeight: 200)
        .task {
            if hasExistingToken && !isEditing {
                await loadProfile()
            }
        }
    }

    // MARK: - Profile View

    private var profileView: some View {
        VStack(spacing: 0) {
            if isLoadingProfile {
                ProgressView("Loading profile...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(height: 180)
            } else if let user {
                VStack(spacing: 12) {
                    if let avatarImage {
                        Image(nsImage: avatarImage)
                            .resizable()
                            .frame(width: 64, height: 64)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 4) {
                        if let name = user.name {
                            Text(name)
                                .font(.title3)
                                .fontWeight(.semibold)
                        }
                        Text("@\(user.login)")
                            .font(.body)
                            .foregroundStyle(.secondary)

                        Text(authMethodLabel)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.fill.quaternary, in: Capsule())
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 16)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.title)
                        .foregroundStyle(.secondary)
                    Text("Could not load profile")
                        .foregroundStyle(.secondary)
                }
                .frame(height: 180)
            }

            Divider()

            Form {
                Picker("Refresh frequency", selection: $pollInterval) {
                    Text("Every minute").tag(TimeInterval(60))
                    Text("Every 2 minutes").tag(TimeInterval(120))
                    Text("Every 5 minutes").tag(TimeInterval(300))
                    Text("Every 10 minutes").tag(TimeInterval(600))
                    Text("Every 15 minutes").tag(TimeInterval(900))
                    Text("Every 30 minutes").tag(TimeInterval(1800))
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Menu("Account") {
                    Button("Sign in with GitHub…") {
                        showDeviceFlow = true
                    }
                    Button("Use Personal Access Token…") {
                        tokenInput = ""
                        showToken = false
                        errorMessage = nil
                        isEditing = true
                    }
                    Divider()
                    Button("Sign Out", role: .destructive) {
                        appState.signOut()
                        dismiss()
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: $showDeviceFlow) {
            DeviceFlowView { token in
                try? KeychainService.saveToken(token)
                KeychainService.saveAuthMethod(.oauth)
                onSave(token)
                showDeviceFlow = false
            } onCancel: {
                showDeviceFlow = false
            }
        }
    }

    // MARK: - Token Editor

    private var tokenEditor: some View {
        VStack(spacing: 0) {
            Form {
                Section("GitHub Personal Access Token") {
                    HStack {
                        if showToken {
                            TextField("ghp_...", text: $tokenInput)
                                .textFieldStyle(.roundedBorder)
                        } else {
                            SecureField("ghp_...", text: $tokenInput)
                                .textFieldStyle(.roundedBorder)
                        }
                        Toggle("Show", isOn: $showToken)
                            .toggleStyle(.checkbox)
                            .fixedSize()
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }

                Section {
                    Text("Create a token at GitHub → Settings → Developer settings → Personal access tokens.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Required scope: **repo** (or **actions:read** for public repos).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button(hasExistingToken ? "Back" : "Cancel") {
                    if hasExistingToken {
                        isEditing = false
                    } else {
                        dismiss()
                    }
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") { saveToken() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(tokenInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
    }

    // MARK: - Actions

    private func saveToken() {
        let trimmed = tokenInput.trimmingCharacters(in: .whitespaces)
        do {
            try KeychainService.saveToken(trimmed)
            KeychainService.saveAuthMethod(.pat)
            onSave(trimmed)
            dismiss()
        } catch {
            errorMessage = "Failed to save: \(error.localizedDescription)"
        }
    }

    private func loadProfile() async {
        guard let token = KeychainService.loadToken() else { return }
        isLoadingProfile = true
        let service = GitHubService(token: token)
        do {
            user = try await service.fetchAuthenticatedUser()
            if let urlString = user?.avatarUrl, let url = URL(string: urlString) {
                let (data, _) = try await URLSession.shared.data(from: url)
                avatarImage = NSImage(data: data)
            }
        } catch {
            // Profile load failed — UI shows fallback
        }
        isLoadingProfile = false
    }
}
