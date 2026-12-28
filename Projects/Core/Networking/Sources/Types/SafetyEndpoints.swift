import Foundation
import Domain

// MARK: - Safety Endpoints

public enum SafetyEndpoints {
    /// 모먼트 신고 — 서버 계약: POST /v1/reports { momentId, reason, detail? }
    static func report(momentId: UUID, reason: ReportReason, detail: String?) -> Endpoint {
        Endpoint(
            path: "/v1/reports",
            method: .post,
            body: ReportRequest(momentId: momentId, reason: reason.rawValue, detail: detail)
        )
    }

    /// 사용자 차단 — 서버 계약: POST /v1/blocks { targetUserId }
    static func block(userId: UUID) -> Endpoint {
        Endpoint(path: "/v1/blocks", method: .post, body: BlockRequest(targetUserId: userId))
    }
}

struct ReportRequest: Encodable, Sendable {
    let momentId: UUID
    let reason: String
    let detail: String?
}

struct BlockRequest: Encodable, Sendable {
    let targetUserId: UUID
}
