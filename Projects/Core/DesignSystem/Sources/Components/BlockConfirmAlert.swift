import SwiftUI

public extension View {
    /// 차단하기 전에 결과를 알리고 한 번 더 묻는 alert. nickname이 있으면 뜬다
    func blockConfirmAlert(
        nickname: String?,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        alert(
            "\(nickname ?? "")님을 차단할까요?",
            isPresented: Binding(get: { nickname != nil }, set: { if !$0 { onCancel() } })
        ) {
            Button("차단하기", role: .destructive, action: onConfirm)
            Button("취소", role: .cancel, action: onCancel)
        } message: {
            Text("서로의 순간이 보이지 않고, 1:1로 연결돼 있다면 연결도 끝나요. 함께 있는 그룹에는 그대로 남아요. 지금은 차단을 해제할 수 없어요.")
        }
    }
}
