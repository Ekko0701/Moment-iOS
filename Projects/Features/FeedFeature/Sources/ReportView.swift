import SwiftUI
import Domain
import MomentUIKit
import CoreKit

/// 모먼트 신고 시트. 이유를 고르면 보낼 수 있고, 상세 내용은 비워도 된다.
struct ReportView: View {
    let state: ReportFeature.State
    let send: (ReportFeature.Action) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                MomentColor.canvas.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: Spacing.lg) {
                        if state.isSent {
                            sentCard
                            MomentPillButton("확인", style: .primary, minHeight: 54) { send(.closeTapped) }
                        } else {
                            form
                        }
                    }
                    .padding(Spacing.lg)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("신고하기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !state.isSent {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("취소") { send(.closeTapped) }
                            .disabled(state.isSubmitting)
                    }
                }
            }
            .alert(
                state.error?.errorDescription ?? "오류가 발생했어요",
                isPresented: Binding(get: { state.error != nil }, set: { if !$0 { send(.dismissError) } })
            ) {
                Button("확인", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(state.isSubmitting)
    }

    @ViewBuilder
    private var form: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("\(state.moment.author.nickname)님의 순간을 신고하는 이유를 골라 주세요")
                .font(MomentTypography.cardTitle)
                .foregroundColor(MomentColor.ink)
            Text("누가 신고했는지 상대방에게 알리지 않아요.")
                .font(MomentTypography.bodySM)
                .foregroundColor(MomentColor.ink.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        SurfaceCard {
            VStack(spacing: 0) {
                ForEach(ReportReason.allCases, id: \.self) { reason in
                    reasonRow(reason)
                    if reason != ReportReason.allCases.last {
                        Rectangle()
                            .fill(MomentColor.ink.opacity(0.1))
                            .frame(height: 1)
                    }
                }
            }
            .padding(.horizontal, Spacing.md)
        }

        VStack(alignment: .trailing, spacing: Spacing.xxs) {
            SurfaceCard {
                TextField("자세한 내용 (선택)", text: Binding(
                    get: { state.detail },
                    set: { send(.detailChanged($0)) }
                ), axis: .vertical)
                .font(MomentTypography.body)
                .foregroundColor(MomentColor.ink)
                .lineLimit(3...8)
                .padding(Spacing.md)
            }
            Text("\(state.detail.utf16.count) / \(ReportReason.detailMaxLength)")
                .font(MomentTypography.caption)
                .foregroundColor(MomentColor.ink.opacity(0.5))
                .accessibilityLabel("글자 수 \(state.detail.utf16.count) / \(ReportReason.detailMaxLength)")
        }

        MomentPillButton(state.isSubmitting ? "보내는 중…" : "신고하기", style: .primary, minHeight: 54) {
            send(.submitTapped)
        }
        .disabled(!state.canSubmit)
        .opacity(state.canSubmit ? 1 : 0.6)
    }

    private func reasonRow(_ reason: ReportReason) -> some View {
        let isSelected = state.reason == reason
        return Button {
            send(.reasonSelected(reason))
        } label: {
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reason.title)
                        .font(.pretendard(size: 15, weight: .semibold))
                        .foregroundColor(MomentColor.ink)
                    Text(reason.examples)
                        .font(MomentTypography.bodySM)
                        .foregroundColor(MomentColor.ink.opacity(0.6))
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(MomentColor.ink.opacity(isSelected ? 1 : 0.3))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var sentCard: some View {
        SurfaceCard {
            VStack(spacing: Spacing.sm) {
                Image(systemName: "checkmark.circle")
                    .font(.title2)
                    .foregroundColor(MomentColor.ink.opacity(0.6))
                    .accessibilityHidden(true)
                Text("신고를 접수했어요")
                    .font(MomentTypography.cardTitle)
                    .foregroundColor(MomentColor.ink)
                Text("\(state.moment.author.nickname)님의 순간을 더 보고 싶지 않다면 같은 메뉴에서 차단할 수 있어요.")
                    .font(MomentTypography.bodySM)
                    .foregroundColor(MomentColor.ink.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(Spacing.md)
        }
    }
}

private extension ReportReason {
    var title: String {
        switch self {
        case .offensive: "욕설·혐오"
        case .spam: "스팸"
        case .other: "기타"
        }
    }

    var examples: String {
        switch self {
        case .offensive: "욕설, 혐오 표현, 괴롭힘"
        case .spam: "광고, 반복해서 올리는 글"
        case .other: "선정적인 사진, 폭력, 그 밖의 문제"
        }
    }
}
