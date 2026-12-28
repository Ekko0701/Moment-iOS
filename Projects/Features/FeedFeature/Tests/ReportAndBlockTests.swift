import ComposableArchitecture
import Foundation
import Testing
import Domain
@testable import FeedFeature

private let partner = UserProfile(id: UUID(), handle: "m_1", nickname: "지은")
private let other = UserProfile(id: UUID(), handle: "m_2", nickname: "민수")

private func moment(by author: UserProfile) -> Moment {
    Moment(id: UUID(), spaceId: UUID(), author: author, text: "글", createdAt: Date())
}

// MARK: - 신고

@Test("이유를 고르기 전과 보내는 중에는 신고할 수 없다")
func reportNeedsReason() {
    var state = ReportFeature.State(moment: moment(by: partner))
    #expect(state.canSubmit == false)

    _ = ReportFeature().reduce(into: &state, action: .reasonSelected(.spam))
    #expect(state.canSubmit)

    _ = ReportFeature().reduce(into: &state, action: .submitTapped)
    #expect(state.isSubmitting)
    #expect(state.canSubmit == false)
}

@Test("상세 내용은 서버가 세는 UTF-16 길이로 500을 넘지 않는다")
func reportDetailIsCapped() {
    var state = ReportFeature.State(moment: moment(by: partner))
    _ = ReportFeature().reduce(into: &state, action: .detailChanged(String(repeating: "가", count: 600)))
    #expect(state.detail.utf16.count == 500)

    _ = ReportFeature().reduce(into: &state, action: .detailChanged(String(repeating: "😀", count: 400)))
    #expect(state.detail.utf16.count == 500)
    #expect(state.detail.count == 250)
}

@MainActor
@Test("신고를 보내면 접수 안내로 바뀌고, 닫으면 시트가 사라진다")
func reportIsSentThenClosed() async {
    let repository = SafetyRepositoryStub()
    let target = moment(by: partner)
    let store = makeStore(moments: [target], repository: repository)

    await store.send(.reportTapped(target)) { $0.report = ReportFeature.State(moment: target) }
    await store.send(.report(.reasonSelected(.offensive))) { $0.report?.reason = .offensive }
    await store.send(.report(.submitTapped)) { $0.report?.isSubmitting = true }
    await store.receive({ if case .report(.submitResponse(target.id, .success)) = $0 { true } else { false } }) {
        $0.report?.isSubmitting = false
        $0.report?.isSent = true
    }
    #expect(await repository.reportedMomentIds == [target.id])
    await store.send(.report(.closeTapped)) { $0.report = nil }
}

@MainActor
@Test("신고가 실패하면 시트를 닫지 않고 고른 이유를 둔 채 오류를 보여 준다")
func reportFailureKeepsDraft() async {
    let error = DomainError.notFound(message: "삭제된 모먼트입니다.")
    let target = moment(by: partner)
    let store = makeStore(moments: [target], repository: SafetyRepositoryStub(error: error))

    await store.send(.reportTapped(target)) { $0.report = ReportFeature.State(moment: target) }
    await store.send(.report(.reasonSelected(.other))) { $0.report?.reason = .other }
    await store.send(.report(.submitTapped)) { $0.report?.isSubmitting = true }
    await store.receive({ if case .report(.submitResponse(_, .failure)) = $0 { true } else { false } }) {
        $0.report?.isSubmitting = false
        $0.report?.error = error
    }
}

// MARK: - 차단

@MainActor
@Test("차단을 확인하면 그 사람의 모먼트만 사라지고 앱에 알린다")
func blockRemovesAuthorMoments() async {
    let repository = SafetyRepositoryStub()
    let kept = moment(by: other)
    let store = makeStore(moments: [moment(by: partner), kept, moment(by: partner)], repository: repository)

    await store.send(.blockTapped(partner)) { $0.blockTarget = partner }
    await store.send(.confirmBlock) {
        $0.blockTarget = nil
        $0.isBlocking = true
    }
    await store.receive({ if case .blockResponse(partner.id, .success) = $0 { true } else { false } }) {
        $0.isBlocking = false
        $0.moments = [kept]
    }
    await store.receive({ if case .delegate(.blocked(userId: partner.id)) = $0 { true } else { false } })
    #expect(await repository.blockedUserIds == [partner.id])
}

@MainActor
@Test("차단을 취소하면 요청을 보내지 않는다")
func cancelBlockSendsNothing() async {
    let repository = SafetyRepositoryStub()
    let store = makeStore(moments: [moment(by: partner)], repository: repository)

    await store.send(.blockTapped(partner)) { $0.blockTarget = partner }
    await store.send(.cancelBlock) { $0.blockTarget = nil }
    await store.send(.confirmBlock)
    #expect(await repository.blockedUserIds.isEmpty)
}

@MainActor
@Test("차단이 실패하면 모먼트를 그대로 두고 오류를 보여 준다")
func blockFailureKeepsMoments() async {
    let error = DomainError.unknown(code: "E", message: "실패")
    let store = makeStore(moments: [moment(by: partner)], repository: SafetyRepositoryStub(error: error))

    await store.send(.blockTapped(partner)) { $0.blockTarget = partner }
    await store.send(.confirmBlock) {
        $0.blockTarget = nil
        $0.isBlocking = true
    }
    await store.receive({ if case .blockResponse(_, .failure) = $0 { true } else { false } }) {
        $0.isBlocking = false
        $0.error = error
    }
}

@MainActor
private func makeStore(moments: [Moment], repository: SafetyRepositoryStub) -> TestStoreOf<FeedFeature> {
    var state = FeedFeature.State()
    state.moments = moments
    return TestStore(initialState: state) {
        FeedFeature()
    } withDependencies: {
        $0.safetyRepository = repository
        $0.safetyUseCase = SafetyUseCase()
    }
}

private actor SafetyRepositoryStub: SafetyRepositoryProtocol {
    private(set) var reportedMomentIds: [UUID] = []
    private(set) var blockedUserIds: [UUID] = []
    private let error: DomainError?

    init(error: DomainError? = nil) {
        self.error = error
    }

    func report(momentId: UUID, reason: ReportReason, detail: String?) async throws {
        if let error { throw error }
        reportedMomentIds.append(momentId)
    }

    func block(userId: UUID) async throws {
        if let error { throw error }
        blockedUserIds.append(userId)
    }
}
