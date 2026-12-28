import Foundation
import SwiftUI
import ComposableArchitecture
import Domain
import Dependencies
import MomentUIKit
import CoreKit

public struct FeedFeature {
    public struct State: Equatable {
        public var moments: [Moment] = []
        public var nextCursor: String? = nil
        public var isLoading = false
        public var isLoadingMore = false
        public var selectedSpaceId: UUID? = nil
        public var error: DomainError? = nil
        /// 마지막 타임라인 요청이 실패한 페이지. 화면은 이 값으로 재시도 버튼을 보여 준다
        public var failedPage: Page? = nil
        /// 열려 있는 신고 시트
        public var report: ReportFeature.State? = nil
        /// 차단할지 묻고 있는 사람
        public var blockTarget: UserProfile? = nil
        public var isBlocking = false

        public init() {}
    }

    public enum Action {
        case onAppear
        case refresh
        case loadMore
        case reactionTapped(momentId: UUID, emoji: String)
        case momentTapped(Moment)
        case dismissError
        case reportTapped(Moment)
        case report(ReportFeature.Action)
        case blockTapped(UserProfile)
        case confirmBlock
        case cancelBlock
        case blockResponse(userId: UUID, Result<Void, DomainError>)
        case delegate(Delegate)

        /// 요청한 스페이스와 페이지 종류를 함께 돌려받아, 그사이 스페이스가 바뀌었으면 응답을 버린다
        case timelineResponse(spaceId: UUID, page: Page, Result<PaginatedMoments, DomainError>)
        /// applied: 낙관적으로 반영한 내 반응, previous: 실패하면 되돌릴 모먼트
        case reactionResponse(momentId: UUID, applied: String?, previous: Moment, Result<Void, DomainError>)

        public enum Delegate: Equatable {
            /// 이 사람을 차단했다. 다른 화면에 남아 있는 그 사람의 모먼트도 치워야 한다
            case blocked(userId: UUID)
        }
    }

    /// 첫 페이지는 목록을 교체하고, 다음 페이지는 이어 붙인다
    public enum Page: Equatable, Sendable {
        case first
        case next
    }

    // 타임라인 요청은 한 번에 하나만 살아 있다. 새 요청이 나가면 이전 요청은 취소된다
    private enum CancelID: Hashable, Sendable {
        case timeline
    }

    private static func loadTimeline(spaceId: UUID, cursor: String?, page: Page) -> Effect<Action> {
        .run { send in
            @Dependency(\.feedUseCase) var feedUseCase
            do {
                let moments = try await feedUseCase.timeline(spaceId: spaceId, cursor: cursor, limit: 20)
                await send(.timelineResponse(spaceId: spaceId, page: page, .success(moments)))
            } catch {
                let domainError = error as? DomainError ?? .unknown(code: "ERROR", message: error.localizedDescription)
                await send(.timelineResponse(spaceId: spaceId, page: page, .failure(domainError)))
            }
        }
        .cancellable(id: CancelID.timeline, cancelInFlight: true)
    }

    public var body: some ReducerOf<Self> {
        Reduce<State, Action> { state, action in
            switch action {
            case .onAppear:
                guard let spaceId = state.selectedSpaceId else {
                    return .none
                }
                state.isLoading = true
                state.isLoadingMore = false
                state.failedPage = nil
                return Self.loadTimeline(spaceId: spaceId, cursor: nil, page: .first)

            case .refresh:
                guard let spaceId = state.selectedSpaceId else {
                    return .none
                }
                state.isLoading = true
                state.isLoadingMore = false
                state.moments = []
                state.nextCursor = nil
                state.failedPage = nil
                return Self.loadTimeline(spaceId: spaceId, cursor: nil, page: .first)

            case .loadMore:
                guard let spaceId = state.selectedSpaceId,
                      let nextCursor = state.nextCursor,
                      !state.isLoading,
                      !state.isLoadingMore else {
                    return .none
                }
                state.isLoadingMore = true
                state.failedPage = nil
                return Self.loadTimeline(spaceId: spaceId, cursor: nextCursor, page: .next)

            case .reactionTapped(let momentId, let emoji):
                // 같은 반응을 다시 누르면 지우고, 다른 반응이면 바꾼다. 서버 응답 전에 선택과 개수를 먼저 반영한다
                guard let index = state.moments.firstIndex(where: { $0.id == momentId }) else { return .none }
                let previous = state.moments[index]
                let applied: String? = previous.myReaction == emoji ? nil : emoji
                state.moments[index] = previous.withMyReaction(applied)
                return .run { send in
                    @Dependency(\.feedUseCase) var feedUseCase
                    let result: Result<Void, DomainError> = await Result {
                        if let applied {
                            try await feedUseCase.react(to: momentId, emoji: applied)
                        } else {
                            try await feedUseCase.removeReaction(from: momentId)
                        }
                    }.mapError { $0 as? DomainError ?? .unknown(code: "ERROR", message: $0.localizedDescription) }
                    await send(.reactionResponse(momentId: momentId, applied: applied, previous: previous, result))
                }

            case .momentTapped:
                return .none

            case .reportTapped(let moment):
                state.report = ReportFeature.State(moment: moment)
                return .none

            case .report(.closeTapped):
                state.report = nil
                return .none

            case .report(let action):
                guard var report = state.report else { return .none }
                let effect = ReportFeature().reduce(into: &report, action: action)
                state.report = report
                return effect.map { .report($0) }

            case .blockTapped(let user):
                guard !state.isBlocking else { return .none }
                state.blockTarget = user
                return .none

            case .cancelBlock:
                state.blockTarget = nil
                return .none

            case .confirmBlock:
                guard let target = state.blockTarget, !state.isBlocking else { return .none }
                state.blockTarget = nil
                state.isBlocking = true
                return .run { [userId = target.id] send in
                    @Dependency(\.safetyUseCase) var safetyUseCase
                    let result: Result<Void, DomainError> = await Result {
                        try await safetyUseCase.block(userId: userId)
                    }.mapError { $0 as? DomainError ?? .unknown(code: "ERROR", message: $0.localizedDescription) }
                    await send(.blockResponse(userId: userId, result))
                }

            case .blockResponse(let userId, .success):
                state.isBlocking = false
                state.moments.removeAll { $0.author.id == userId }
                return .send(.delegate(.blocked(userId: userId)))

            case .blockResponse(_, .failure(let error)):
                state.isBlocking = false
                state.error = error
                return .none

            case .delegate:
                return .none

            case .dismissError:
                state.error = nil
                return .none

            case .timelineResponse(let spaceId, _, _) where spaceId != state.selectedSpaceId:
                return .none

            case .timelineResponse(_, let page, .success(let paginated)):
                switch page {
                case .first:
                    state.moments = paginated.moments
                    state.isLoading = false
                case .next:
                    state.moments.append(contentsOf: paginated.moments)
                    state.isLoadingMore = false
                }
                state.nextCursor = paginated.nextCursor
                state.failedPage = nil
                state.error = nil
                return .none

            case .timelineResponse(_, let page, .failure(let error)):
                state.isLoading = false
                state.isLoadingMore = false
                state.failedPage = page
                // 다음 페이지 실패는 목록 끝의 재시도 버튼으로 알린다
                if page == .first { state.error = error }
                return .none

            case .reactionResponse(_, _, _, .success):
                state.error = nil
                return .none

            case .reactionResponse(let momentId, let applied, let previous, .failure(let error)):
                // 그사이 다른 반응을 누르지 않았을 때만 되돌린다
                if let index = state.moments.firstIndex(where: { $0.id == momentId }),
                   state.moments[index].myReaction == applied {
                    state.moments[index] = previous
                }
                state.error = error
                return .none
            }
        }
    }

    public init() {}
}

extension FeedFeature: Reducer {}

public typealias FeedFeatureReducer = FeedFeature
