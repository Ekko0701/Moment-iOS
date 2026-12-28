import Foundation

/// 모먼트를 신고하는 이유. rawValue는 서버가 받는 값이다
public enum ReportReason: String, Sendable, Equatable, CaseIterable {
    case offensive = "OFFENSIVE"
    case spam = "SPAM"
    case other = "OTHER"

    /// 서버가 받는 상세 내용의 최대 길이. 서버는 UTF-16 길이로 센다
    public static let detailMaxLength = 500
}
