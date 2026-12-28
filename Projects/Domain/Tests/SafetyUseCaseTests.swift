import Dependencies
import Foundation
import Testing
@testable import Domain

@Test("신고 상세 내용은 앞뒤 공백을 지워 보내고, 비어 있으면 보내지 않는다")
func reportTrimsDetail() async throws {
    let repository = SafetyRepositoryStub()
    let useCase = withDependencies { $0.safetyRepository = repository } operation: { SafetyUseCase() }

    try await useCase.report(momentId: UUID(), reason: .other, detail: "  불쾌한 사진 \n")
    try await useCase.report(momentId: UUID(), reason: .spam, detail: "  \n ")

    #expect(await repository.reportedDetails == ["불쾌한 사진", nil])
}

@Test("이미 차단 관계인 사람을 차단하면 성공으로 본다")
func blockingTwiceSucceeds() async throws {
    let repository = SafetyRepositoryStub(blockError: .conflict(message: "이미 차단한 사용자입니다."))
    let useCase = withDependencies { $0.safetyRepository = repository } operation: { SafetyUseCase() }

    try await useCase.block(userId: UUID())
}

@Test("차단 요청이 실패하면 오류를 그대로 던진다")
func blockFailureIsThrown() async {
    let repository = SafetyRepositoryStub(blockError: .notFound(message: "없음"))
    let useCase = withDependencies { $0.safetyRepository = repository } operation: { SafetyUseCase() }

    await #expect(throws: DomainError.notFound(message: "없음")) {
        try await useCase.block(userId: UUID())
    }
}

private actor SafetyRepositoryStub: SafetyRepositoryProtocol {
    private(set) var reportedDetails: [String?] = []
    private let blockError: DomainError?

    init(blockError: DomainError? = nil) {
        self.blockError = blockError
    }

    func report(momentId: UUID, reason: ReportReason, detail: String?) async throws {
        reportedDetails.append(detail)
    }

    func block(userId: UUID) async throws {
        if let blockError { throw blockError }
    }
}
