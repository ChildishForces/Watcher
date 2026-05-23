import Testing
import Foundation
@testable import Watcher

struct GitHubModelsTests {

    @Test func decodeWorkflowsResponse() throws {
        let json = """
        {
            "total_count": 2,
            "workflows": [
                {"id": 1, "name": "CI", "path": ".github/workflows/ci.yml", "state": "active", "html_url": "https://github.com/owner/repo/actions/workflows/ci.yml"},
                {"id": 2, "name": "Deploy", "path": ".github/workflows/deploy.yml", "state": "disabled_manually", "html_url": "https://github.com/owner/repo/actions/workflows/deploy.yml"}
            ]
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(WorkflowsResponse.self, from: data)
        #expect(response.totalCount == 2)
        #expect(response.workflows.count == 2)
        #expect(response.workflows[0].name == "CI")
        #expect(response.workflows[1].state == "disabled_manually")
    }

    @Test func decodeWorkflowRunsResponse() throws {
        let json = """
        {
            "total_count": 1,
            "workflow_runs": [
                {
                    "id": 100,
                    "name": "CI",
                    "head_branch": "main",
                    "status": "completed",
                    "conclusion": "success",
                    "workflow_id": 1,
                    "run_number": 42,
                    "created_at": "2026-01-01T00:00:00Z",
                    "updated_at": "2026-01-01T00:05:00Z",
                    "html_url": "https://github.com/owner/repo/actions/runs/100"
                }
            ]
        }
        """
        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response = try decoder.decode(WorkflowRunsResponse.self, from: data)
        #expect(response.workflowRuns.count == 1)
        #expect(response.workflowRuns[0].conclusion == "success")
        #expect(response.workflowRuns[0].statusLabel == "Passed")
        #expect(response.workflowRuns[0].runNumber == 42)
        #expect(response.workflowRuns[0].headBranch == "main")
    }

    @Test func workflowRunWithNullConclusion() throws {
        let json = """
        {
            "total_count": 1,
            "workflow_runs": [
                {
                    "id": 200,
                    "name": "CI",
                    "head_branch": "feature",
                    "status": "in_progress",
                    "conclusion": null,
                    "workflow_id": 1,
                    "run_number": 43,
                    "created_at": "2026-01-01T00:00:00Z",
                    "updated_at": "2026-01-01T00:01:00Z",
                    "html_url": "https://github.com/owner/repo/actions/runs/200"
                }
            ]
        }
        """
        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response = try decoder.decode(WorkflowRunsResponse.self, from: data)
        #expect(response.workflowRuns[0].conclusion == nil)
        #expect(response.workflowRuns[0].status == "in_progress")
        #expect(response.workflowRuns[0].statusLabel == "Running")
    }
}

// MARK: - OAuth Response Model Tests

struct OAuthModelsTests {

    @Test func decodeDeviceCodeResponse() throws {
        let json = """
        {
            "device_code": "abc123",
            "user_code": "ABCD-1234",
            "verification_uri": "https://github.com/login/device",
            "expires_in": 900,
            "interval": 5
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(DeviceCodeResponse.self, from: data)
        #expect(response.deviceCode == "abc123")
        #expect(response.userCode == "ABCD-1234")
        #expect(response.verificationUri == "https://github.com/login/device")
        #expect(response.expiresIn == 900)
        #expect(response.interval == 5)
    }

    @Test func decodeAccessTokenSuccessResponse() throws {
        let json = """
        {
            "access_token": "gho_abc123",
            "token_type": "bearer",
            "scope": "repo"
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(AccessTokenResponse.self, from: data)
        #expect(response.accessToken == "gho_abc123")
        #expect(response.tokenType == "bearer")
        #expect(response.error == nil)
    }

    @Test func decodeAccessTokenPendingResponse() throws {
        let json = """
        {
            "error": "authorization_pending"
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(AccessTokenResponse.self, from: data)
        #expect(response.accessToken == nil)
        #expect(response.error == "authorization_pending")
    }

    @Test func decodeAccessTokenSlowDownResponse() throws {
        let json = """
        {
            "error": "slow_down",
            "interval": 10
        }
        """
        let data = json.data(using: .utf8)!
        let response = try JSONDecoder().decode(AccessTokenResponse.self, from: data)
        #expect(response.error == "slow_down")
        #expect(response.interval == 10)
    }
}
