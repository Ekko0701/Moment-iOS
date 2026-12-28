import ComposableArchitecture
import Foundation
import Testing
import Domain
@testable import SettingsFeature

@Test("초기 설정 상태는 확인 다이얼로그가 모두 닫혀 있다")
func initialState() {
    let state = SettingsFeature.State()
    #expect(state.showDisconnectConfirm == false)
    #expect(state.showDeleteAccountConfirm == false)
    #expect(state.userProfile == nil)
}

@Test("닉네임은 2~12자이고 지금과 다를 때만 저장할 수 있다")
func nicknameSubmitRules() {
    var state = SettingsFeature.State()
    state.userProfile = UserProfile(id: UUID(), handle: "moment_1", nickname: "동주")

    state.nicknameInput = "동"
    #expect(state.canSubmitNickname == false)

    state.nicknameInput = " 동주 "
    #expect(state.canSubmitNickname == false)

    state.nicknameInput = "동주2"
    #expect(state.canSubmitNickname == true)

    state.isLoading = true
    #expect(state.canSubmitNickname == false)
}

@Test("닉네임 입력은 12자에서 잘린다")
func nicknameInputIsCapped() {
    var state = SettingsFeature.State()
    _ = SettingsFeature().reduce(into: &state, action: .nicknameChanged(String(repeating: "가", count: 15)))
    #expect(state.nicknameInput.count == 12)
}

@Test("스페이스 이름은 10자까지, 비우기도 저장할 수 있다")
func spaceNameSubmitRules() {
    var state = SettingsFeature.State()
    state.currentSpace = Space(id: UUID(), type: .oneToOne, name: "우리집", maxMembers: 2, status: "ACTIVE",
                               members: [], createdAt: Date())

    state.spaceNameInput = "우리집"
    #expect(state.canSubmitSpaceName == false)

    state.spaceNameInput = ""
    #expect(state.canSubmitSpaceName == true)

    _ = SettingsFeature().reduce(into: &state, action: .spaceNameChanged(String(repeating: "나", count: 14)))
    #expect(state.spaceNameInput.count == 10)
    #expect(state.canSubmitSpaceName == true)
}

@MainActor
@Test("로그아웃하면 저장된 토큰을 지운 뒤 로그인 화면으로 보낸다")
func logoutDeletesTokensBeforeLeaving() async {
    let repository = AuthRepositoryStub()
    let store = makeStore(authRepository: repository)

    await store.send(.logoutTapped) { $0.isLoading = true }
    await store.receive({ if case .logoutResponse(.success) = $0 { true } else { false } }) {
        $0.isLoading = false
    }
    #expect(await repository.logoutCount == 1)
    await store.receive({ if case .delegate(.loggedOut) = $0 { true } else { false } })
}

@MainActor
@Test("토큰을 지우지 못하면 로그인 화면으로 보내지 않고 오류를 보여 준다")
func logoutFailureStaysSignedIn() async {
    let store = makeStore(authRepository: AuthRepositoryStub(logoutError: URLError(.unknown)))

    await store.send(.logoutTapped) { $0.isLoading = true }
    await store.receive({ if case .logoutResponse(.failure) = $0 { true } else { false } }) {
        $0.isLoading = false
        $0.error = .unknown(code: "LOGOUT_FAILED", message: "로그아웃하지 못했어요. 다시 시도해 주세요.")
    }
}

@Test("차단할 상대는 1:1로 연결돼 있고 내 정보를 받은 뒤에만 있다")
func partnerNeedsProfileAndSpace() {
    let me = UserProfile(id: UUID(), handle: "me", nickname: "동주")
    let partner = UserProfile(id: UUID(), handle: "partner", nickname: "지은")
    var state = SettingsFeature.State()
    state.currentSpace = Space(id: UUID(), type: .oneToOne, maxMembers: 2, status: "ACTIVE",
                               members: [me, partner], createdAt: Date())
    _ = SettingsFeature().reduce(into: &state, action: .blockPartnerTapped)
    #expect(state.partner == nil)
    #expect(state.showBlockConfirm == false)

    state.userProfile = me
    _ = SettingsFeature().reduce(into: &state, action: .blockPartnerTapped)
    #expect(state.partner == partner)
    #expect(state.showBlockConfirm)

    _ = SettingsFeature().reduce(into: &state, action: .confirmBlockPartner)
    #expect(state.showBlockConfirm == false)
    #expect(state.isLoading)
}

@MainActor
private func makeStore(authRepository: AuthRepositoryStub) -> TestStoreOf<SettingsFeature> {
    TestStore(initialState: SettingsFeature.State()) {
        SettingsFeature()
    } withDependencies: {
        $0.authRepository = authRepository
        $0.settingsUseCase = SettingsUseCase()
    }
}

/// 로그아웃만 쓰는 인증 저장소. 호출 횟수를 세고, 정해 둔 오류를 던질 수 있다
private actor AuthRepositoryStub: AuthRepositoryProtocol {
    private(set) var logoutCount = 0
    private let logoutError: Error?

    init(logoutError: Error? = nil) {
        self.logoutError = logoutError
    }

    func logout() async throws {
        logoutCount += 1
        if let logoutError { throw logoutError }
    }

    func loginWithApple(credential: AppleLoginCredential, nickname: String) async throws -> (tokenPair: TokenPair, isNewUser: Bool) {
        throw DomainError.unauthorized
    }

    func signUpWithEmail(email: String, password: String, nickname: String) async throws -> (tokenPair: TokenPair, isNewUser: Bool) {
        throw DomainError.unauthorized
    }

    func loginWithEmail(email: String, password: String) async throws -> TokenPair {
        throw DomainError.unauthorized
    }

    func refresh(refreshToken: String) async throws -> TokenPair {
        throw DomainError.unauthorized
    }
}
