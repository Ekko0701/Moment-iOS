import ProjectDescription

// MARK: - SPM 패키지 단일 선언
// 모든 모듈 프로젝트가 같은 버전을 쓰도록 여기서만 버전을 관리한다.

public enum MomentPackage {
    // Package.resolved가 워크스페이스 생성물이라 추적되지 않으므로 여기서 마이너까지 고정한다.
    // 최신(1.26 + swift-navigation 2.10)은 Xcode 26 테스트/앱 링크 단계에서
    // SwiftNavigation 심볼 누락(ld: symbol not found)을 일으킨다.
    public static let composableArchitecture: Package = .remote(
        url: "https://github.com/pointfreeco/swift-composable-architecture.git",
        requirement: .exact("1.26.0"))
    // TCA의 전이 의존성이지만 최신(2.10.x)이 링크를 깨뜨려 직접 선언으로 해석 범위를 제한한다.
    public static let swiftNavigation: Package = .remote(
        url: "https://github.com/pointfreeco/swift-navigation",
        requirement: .upToNextMinor(from: "2.11.1"))
    // 매크로 도구용 swift-syntax — 600으로 내려가면 SwiftNavigationMacros에 중복 링크된다.
    public static let swiftSyntax: Package = .remote(
        url: "https://github.com/swiftlang/swift-syntax",
        requirement: .upToNextMinor(from: "603.0.2"))
    public static let dependencies: Package = .remote(
        url: "https://github.com/pointfreeco/swift-dependencies.git",
        requirement: .upToNextMajor(from: "1.0.0"))
    public static let alamofire: Package = .remote(
        url: "https://github.com/Alamofire/Alamofire.git",
        requirement: .upToNextMajor(from: "5.8.0"))
}

// MARK: - 앱 버전 단일 선언
// 앱과 위젯은 같은 버전·빌드 번호를 써야 스토어 검증을 통과하므로 여기서만 정한다.

public enum MomentVersion {
    /// 사용자에게 보이는 버전 (CFBundleShortVersionString). 출시할 때 여기를 올린다
    public static let marketing = "0.0.1"

    /// 빌드 번호 (CFBundleVersion). 배포 파이프라인이 `TUIST_BUILD_NUMBER`로 넣어 주고,
    /// 넣지 않은 로컬 빌드는 1을 쓴다. `tuist generate` 시점에 정해진다.
    public static let build = Environment.buildNumber.getString(default: "1")

    /// 앱·위젯 타깃이 함께 쓰는 빌드 설정
    public static let buildSettings: SettingsDictionary = [
        "MARKETING_VERSION": .string(marketing),
        "CURRENT_PROJECT_VERSION": .string(build),
    ]

    /// Info.plist가 빌드 설정을 따라가게 하는 항목
    public static let infoPlist: [String: Plist.Value] = [
        "CFBundleShortVersionString": "$(MARKETING_VERSION)",
        "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
    ]
}

// MARK: - 모듈 간 참조 단일 선언
// 경로 문자열이 여러 매니페스트에 흩어지지 않도록 여기서만 정의한다.

public enum ModuleDependency {
    public static let domain: TargetDependency = .project(
        target: "Domain", path: .relativeToRoot("Projects/Domain"))
    public static let coreKit: TargetDependency = .project(
        target: "CoreKit", path: .relativeToRoot("Projects/Core/CoreKit"))
    public static let designSystem: TargetDependency = .project(
        target: "MomentUIKit", path: .relativeToRoot("Projects/Core/DesignSystem"))
    public static let networking: TargetDependency = .project(
        target: "Networking", path: .relativeToRoot("Projects/Core/Networking"))

    public static func feature(_ name: String) -> TargetDependency {
        .project(target: name, path: .relativeToRoot("Projects/Features/\(name)"))
    }
}

// MARK: - 프로젝트 표준형

// MARK: - 빌드 컨피규레이션 단일 선언
// Debug(운영 서버) / Debug-Local(로컬 서버, LOCAL_SERVER 조건) / Release(운영 서버).
// 워크스페이스의 모든 프로젝트가 같은 컨피규레이션 셋을 가져야 스킴 빌드 시 불일치가 없다.

public enum MomentConfiguration {
    public static let all: [Configuration] = [
        .debug(name: "Debug"),
        .debug(
            name: "Debug-Local",
            settings: ["SWIFT_ACTIVE_COMPILATION_CONDITIONS": "$(inherited) LOCAL_SERVER"]),
        .release(name: "Release"),
    ]

    /// 서명이 필요한 타깃(앱, 위젯)용. Debug는 Xcode 자동 서명, Release는 배포용 수동 서명을 쓴다
    public static func signed(bundleId: String) -> [Configuration] {
        [
            .debug(name: "Debug"),
            .debug(name: "Debug-Local"),
            .release(name: "Release", settings: MomentSigning.distribution(bundleId: bundleId)),
        ]
    }
}

// MARK: - 서명 단일 선언

public enum MomentSigning {
    /// Apple Developer 팀 ID. 비밀 값이 아니며 앱 번들에도 그대로 들어간다
    public static let teamID = "34JS69S5XZ"

    /// 모든 구성이 함께 쓰는 설정
    public static let base: SettingsDictionary = [
        "DEVELOPMENT_TEAM": .string(teamID),
    ]

    /// App Store·TestFlight에 올리는 빌드의 서명.
    /// 프로파일 이름은 fastlane match가 만드는 이름("match AppStore <번들 ID>")과 같아야 한다
    public static func distribution(bundleId: String) -> SettingsDictionary {
        [
            "CODE_SIGN_STYLE": "Manual",
            "CODE_SIGN_IDENTITY": "Apple Distribution",
            "PROVISIONING_PROFILE_SPECIFIER": .string("match AppStore \(bundleId)"),
        ]
    }
}

public extension Project {
    private static let deploymentTarget: DeploymentTargets = .iOS("17.0")
    private static let baseSettings: Settings = .settings(
        base: ["SWIFT_ALLOW_MACRO_ATTESTATIONS": "YES"],
        configurations: MomentConfiguration.all)

    /// 프레임워크 모듈 표준형: Sources/** (+ 선택적으로 Tests/**)
    static func module(
        name: String,
        bundleId: String,
        packages: [Package] = [],
        dependencies: [TargetDependency] = [],
        hasTests: Bool = false,
        testDependencies: [TargetDependency] = []
    ) -> Project {
        var targets: [Target] = [
            .target(
                name: name,
                destinations: [.iPhone],
                product: .framework,
                bundleId: bundleId,
                deploymentTargets: deploymentTarget,
                sources: ["Sources/**"],
                dependencies: dependencies
            ),
        ]
        if hasTests {
            // 테스트 번들은 @testable import로 대상 모듈을 링크하지만,
            // TCA 매크로가 생성한 코드가 참조하는 패키지 심볼(ComposableArchitecture 등)은
            // 테스트 타깃에도 직접 링크되어 있어야 링크 단계에서 해소된다.
            targets.append(
                .target(
                    name: "\(name)Tests",
                    destinations: [.iPhone],
                    product: .unitTests,
                    bundleId: "\(bundleId).tests",
                    deploymentTargets: deploymentTarget,
                    sources: ["Tests/**"],
                    dependencies: [.target(name: name)] + testDependencies
                ))
        }
        return Project(
            name: name,
            packages: packages,
            settings: baseSettings,
            targets: targets
        )
    }

    /// Feature 모듈 표준형: TCA + Domain/DesignSystem/CoreKit 의존
    /// Networking은 Domain 모듈(UseCase 경로)을 통해만 접근하므로 직접 의존하지 않음
    static func feature(
        name: String,
        bundleIdSuffix: String,
        hasTests: Bool = true
    ) -> Project {
        module(
            name: name,
            bundleId: "com.moment.features.\(bundleIdSuffix)",
            packages: [
                MomentPackage.composableArchitecture,
                MomentPackage.dependencies,
                MomentPackage.swiftNavigation,
                MomentPackage.swiftSyntax,
            ],
            dependencies: [
                ModuleDependency.domain,
                ModuleDependency.designSystem,
                ModuleDependency.coreKit,
                .package(product: "ComposableArchitecture"),
                .package(product: "Dependencies"),
            ],
            hasTests: hasTests,
            testDependencies: [
                .package(product: "ComposableArchitecture"),
                .package(product: "Dependencies"),
            ]
        )
    }
}
