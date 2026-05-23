import Foundation

// MARK: - Response Models

struct DeviceCodeResponse: Codable {
    let deviceCode: String
    let userCode: String
    let verificationUri: String
    let expiresIn: Int
    let interval: Int

    enum CodingKeys: String, CodingKey {
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationUri = "verification_uri"
        case expiresIn = "expires_in"
        case interval
    }
}

struct AccessTokenResponse: Codable {
    let accessToken: String?
    let tokenType: String?
    let scope: String?
    let error: String?
    let errorDescription: String?
    let interval: Int?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case scope
        case error
        case errorDescription = "error_description"
        case interval
    }
}

// MARK: - Device Flow Errors

enum DeviceFlowError: LocalizedError {
    case invalidResponse
    case networkError(Error)
    case codeExpired
    case accessDenied
    case decodingError(Error)
    case unexpectedError(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from GitHub. Check OAuthConfig.swift."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .codeExpired:
            return "The sign-in code has expired. Please try again."
        case .accessDenied:
            return "Access was denied. Please try again."
        case .decodingError(let error):
            return "Response parsing error: \(error.localizedDescription)"
        case .unexpectedError(let msg):
            return msg
        }
    }
}

// MARK: - Device Flow State

enum DeviceFlowState: Equatable {
    case idle
    case requestingCode
    case waitingForUser(userCode: String, verificationUri: String)
    case success(token: String)
    case failed(message: String)
}

// MARK: - Device Flow Service

@Observable
@MainActor
final class DeviceFlowService {
    private(set) var state: DeviceFlowState = .idle
    private var pollingTask: Task<Void, Never>?

    func startDeviceFlow() {
        pollingTask?.cancel()
        state = .requestingCode

        pollingTask = Task {
            do {
                let deviceCode = try await requestDeviceCode()
                state = .waitingForUser(
                    userCode: deviceCode.userCode,
                    verificationUri: deviceCode.verificationUri
                )
                let token = try await pollForToken(
                    deviceCode: deviceCode.deviceCode,
                    interval: deviceCode.interval,
                    expiresIn: deviceCode.expiresIn
                )
                state = .success(token: token)
            } catch is CancellationError {
                state = .idle
            } catch let error as DeviceFlowError {
                state = .failed(message: error.localizedDescription)
            } catch {
                state = .failed(message: error.localizedDescription)
            }
        }
    }

    func cancel() {
        pollingTask?.cancel()
        pollingTask = nil
        state = .idle
    }

    func reset() {
        pollingTask?.cancel()
        pollingTask = nil
        state = .idle
    }

    // MARK: - Step 1: Request Device Code

    private func requestDeviceCode() async throws -> DeviceCodeResponse {
        let url = URL(string: "https://github.com/login/device/code")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = "client_id=\(OAuthConfig.clientId)&scope=\(OAuthConfig.scope)"
        request.httpBody = body.data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        do {
            return try JSONDecoder().decode(DeviceCodeResponse.self, from: data)
        } catch {
            throw DeviceFlowError.decodingError(error)
        }
    }

    // MARK: - Step 2: Poll for Access Token

    private func pollForToken(
        deviceCode: String,
        interval: Int,
        expiresIn: Int
    ) async throws -> String {
        let url = URL(string: "https://github.com/login/oauth/access_token")!
        var currentInterval = interval
        let deadline = Date().addingTimeInterval(TimeInterval(expiresIn))

        while Date() < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(currentInterval))
            try Task.checkCancellation()

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

            let body = [
                "client_id=\(OAuthConfig.clientId)",
                "device_code=\(deviceCode)",
                "grant_type=urn:ietf:params:oauth:grant-type:device_code"
            ].joined(separator: "&")
            request.httpBody = body.data(using: .utf8)

            let (data, _) = try await URLSession.shared.data(for: request)
            let response: AccessTokenResponse
            do {
                response = try JSONDecoder().decode(AccessTokenResponse.self, from: data)
            } catch {
                throw DeviceFlowError.decodingError(error)
            }

            if let token = response.accessToken {
                return token
            }

            switch response.error {
            case "authorization_pending":
                continue
            case "slow_down":
                if let newInterval = response.interval {
                    currentInterval = newInterval
                } else {
                    currentInterval += 5
                }
                continue
            case "expired_token":
                throw DeviceFlowError.codeExpired
            case "access_denied":
                throw DeviceFlowError.accessDenied
            default:
                throw DeviceFlowError.unexpectedError(
                    response.errorDescription ?? response.error ?? "Unknown error"
                )
            }
        }

        throw DeviceFlowError.codeExpired
    }
}
