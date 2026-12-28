import Foundation

public protocol SafetyRepositoryProtocol: Sendable {
    func report(momentId: UUID, reason: ReportReason, detail: String?) async throws
    func block(userId: UUID) async throws
}
