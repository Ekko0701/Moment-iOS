import Foundation
import Domain

public final class SafetyRepositoryImpl: SafetyRepositoryProtocol {
    private let apiClient: APIClientProtocol

    public init(apiClient: APIClientProtocol) {
        self.apiClient = apiClient
    }

    public func report(momentId: UUID, reason: ReportReason, detail: String?) async throws {
        try await apiClient.requestVoid(SafetyEndpoints.report(momentId: momentId, reason: reason, detail: detail))
    }

    public func block(userId: UUID) async throws {
        try await apiClient.requestVoid(SafetyEndpoints.block(userId: userId))
    }
}
