import Foundation
import ComposableArchitecture
import Domain
import Dependencies

/// 모먼트 신고 — 이유를 고르고 상세 내용을 덧붙여 보낸다. 보낸 뒤에는 접수 안내를 보여 준다.
public struct ReportFeature {
    public struct State: Equatable {
        public let moment: Moment
        public var reason: ReportReason? = nil
        public var detail = ""
        public var isSubmitting = false
        public var isSent = false
        public var error: DomainError? = nil

        public init(moment: Moment) {
            self.moment = moment
        }

        public var canSubmit: Bool { reason != nil && !isSubmitting && !isSent }
    }

    public enum Action {
        case reasonSelected(ReportReason)
        case detailChanged(String)
        case submitTapped
        /// 신고한 모먼트를 함께 돌려받아, 그사이 다른 신고 화면이 열렸으면 응답을 버린다
        case submitResponse(momentId: UUID, Result<Void, DomainError>)
        case closeTapped
        case dismissError
    }

    public var body: some ReducerOf<Self> {
        Reduce<State, Action> { state, action in
            switch action {
            case .reasonSelected(let reason):
                state.reason = reason
                return .none

            case .detailChanged(let detail):
                var limited = String(detail.prefix(ReportReason.detailMaxLength))
                while limited.utf16.count > ReportReason.detailMaxLength { limited.removeLast() }
                state.detail = limited
                return .none

            case .submitTapped:
                guard state.canSubmit, let reason = state.reason else { return .none }
                state.isSubmitting = true
                return .run { [momentId = state.moment.id, detail = state.detail] send in
                    @Dependency(\.safetyUseCase) var safetyUseCase
                    let result: Result<Void, DomainError> = await Result {
                        try await safetyUseCase.report(momentId: momentId, reason: reason, detail: detail)
                    }.mapError { $0 as? DomainError ?? .unknown(code: "ERROR", message: $0.localizedDescription) }
                    await send(.submitResponse(momentId: momentId, result))
                }

            case .submitResponse(let momentId, _) where momentId != state.moment.id:
                return .none

            case .submitResponse(_, .success):
                state.isSubmitting = false
                state.isSent = true
                return .none

            case .submitResponse(_, .failure(let error)):
                state.isSubmitting = false
                state.error = error
                return .none

            case .dismissError:
                state.error = nil
                return .none

            case .closeTapped:
                return .none
            }
        }
    }

    public init() {}
}

extension ReportFeature: Reducer {}
