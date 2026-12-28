import Dependencies
import Foundation

/// 신고·차단 유스케이스.
public struct SafetyUseCase: Sendable {
    @Dependency(\.safetyRepository) private var safetyRepository

    public init() {}

    /// 상세 내용은 앞뒤 공백을 지우고, 남는 글이 없으면 보내지 않는다
    public func report(momentId: UUID, reason: ReportReason, detail: String) async throws {
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        try await safetyRepository.report(momentId: momentId, reason: reason, detail: trimmed.isEmpty ? nil : trimmed)
    }

    /// 두 사람을 차단 관계로 만든다. 이미 차단 관계면 서버가 conflict로 답하는데, 원하던 상태이므로 성공으로 본다
    public func block(userId: UUID) async throws {
        do {
            try await safetyRepository.block(userId: userId)
        } catch DomainError.conflict {
            return
        }
    }
}

public extension DependencyValues {
    var safetyUseCase: SafetyUseCase {
        get { self[SafetyUseCaseKey.self] }
        set { self[SafetyUseCaseKey.self] = newValue }
    }
}

private enum SafetyUseCaseKey: DependencyKey {
    static let liveValue = SafetyUseCase()
}
