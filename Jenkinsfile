// Moment iOS 배포 파이프라인.
// 태그 ios/v* 가 올라오면 테스트를 돌리고 TestFlight에 올린다.
// 무엇을 어떻게 빌드하는지는 fastlane/Fastfile에 있고, 여기서는 순서와 실행 환경만 정한다.

pipeline {
    agent any

    options {
        timestamps()
        // 같은 Mac의 키체인과 빌드 폴더를 함께 쓰므로 한 번에 하나만 돌린다
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    parameters {
        choice(
            name: 'LANE',
            choices: ['beta', 'test'],
            description: 'beta: 테스트 후 TestFlight에 올린다. test: 테스트만 돌리고 올리지 않는다.'
        )
    }

    environment {
        FASTLANE_SKIP_UPDATE_CHECK = '1'
        // gem을 작업 폴더 안에 설치하고, Gemfile.lock과 다르면 실패시킨다
        BUNDLE_PATH = 'vendor/bundle'
        BUNDLE_FROZEN = 'true'
    }

    stages {
        stage('도구 준비') {
            steps {
                echo "빌드 대상: ${env.GIT_BRANCH} (${env.GIT_COMMIT}), LANE=${params.LANE}"
                // .mise.toml에 적힌 Tuist, Ruby, xcbeautify
                sh 'mise install'
                sh 'mise exec -- bundle install'
            }
        }

        stage('테스트') {
            steps {
                // caffeinate: 실행하는 동안 Mac이 잠들지 않게 한다
                sh 'caffeinate -i mise exec -- bundle exec fastlane test'
            }
        }

        stage('TestFlight 업로드') {
            // 태그 ios/v* 에서 돌 때만 올린다. 브랜치를 시험 삼아 돌려도 업로드되지 않는다
            when {
                allOf {
                    expression { params.LANE == 'beta' }
                    expression { (env.GIT_BRANCH ?: '') ==~ /.*tags\/ios\/v.*/ }
                }
            }
            steps {
                // API 키와 match 암호가 든 파일을 이 단계에서만 꺼내 쓴다
                withCredentials([file(credentialsId: 'moment-fastlane-env', variable: 'FASTLANE_ENV_FILE')]) {
                    sh 'cp "$FASTLANE_ENV_FILE" fastlane/.env'
                    sh 'caffeinate -i mise exec -- bundle exec fastlane beta'
                }
            }
        }
    }

    post {
        always {
            // 비밀 값 파일을 작업 폴더에 남기지 않는다
            sh 'rm -f fastlane/.env'
        }
        failure {
            // 실패 원인을 볼 수 있게 테스트 결과와 빌드 로그를 남긴다
            archiveArtifacts artifacts: 'fastlane/test_output/**, fastlane/logs/**', allowEmptyArchive: true
        }
    }
}
