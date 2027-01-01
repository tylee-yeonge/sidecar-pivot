# Changelog

이 파일은 Sidecar Pivot의 버전별 변경 사항을 기록한다.

- 형식은 [Keep a Changelog 1.1.0](https://keepachangelog.com/ko/1.1.0/)을 따른다.
- 버전 번호는 [Semantic Versioning 2.0.0](https://semver.org/lang/ko/)을 따른다.
- 버전 번호의 원본은 `Resources/Info.plist`의 `CFBundleShortVersionString`이다.
- 릴리스할 때는 `Info.plist`의 버전, 이 파일의 항목, git 태그 `vX.Y.Z`를 함께 올린다.
- 태그 `vX.Y.Z`를 푸시하면 GitHub Actions가 테스트를 돌리고 DMG를 만들어 GitHub 릴리스에 올린다. 릴리스 본문은 이 파일의 해당 버전 항목에 내려받기와 설치 안내를 붙인 것이다.

## [Unreleased]

## [1.1.0] - 2027-01-01

### Added

- 이전 상태 복원. 앱은 사용자가 스위치나 메뉴로 정한 세로 모드의 켜짐 여부를 저장한다. 실행할 때 마지막 상태가 켜짐이면 세로 모드를 바로 켜고 제어 창은 띄우지 않는다. 이때 Sidecar가 연결되어 있지 않으면 오류 창 없이 제어 창을 띄운다. 제어 창의 "실행할 때 이전 상태로 시작" 체크박스로 끌 수 있다. 기본값은 켜짐이다.
- 커서 속도 자동 맞춤. 제어 창의 "자동" 체크박스를 켜면 앱이 메인 화면과 아이패드의 포인트 밀도를 비교해 이동 배율을 정한다. 같은 손 움직임에 커서가 두 화면에서 같은 길이를 간다. 기본값은 켜짐이다. 끄면 슬라이더로 정한 배율을 쓴다.
- DMG 배포. GitHub 릴리스에 Apple Silicon용 `SidecarPivot-macOS-arm64.dmg`를 올린다. 모든 릴리스를 같은 자체 서명 인증서로 서명한다. 같은 인증서로 서명한 릴리스끼리는 새 버전으로 바꿔도 화면 기록 권한이 유지된다.
- `README.md`. 설치, 사용법, 동작 방식, 빌드와 릴리스 절차를 적었다.
- 디스크 이미지 스크립트 `scripts/make-dmg.sh`. 앱과 Applications 폴더 바로가기를 담은 `build/SidecarPivot-macOS-arm64.dmg`를 만든다.
- 릴리스 워크플로 `.github/workflows/release.yml`. 태그 푸시, 릴리스 게시, 수동 실행에 반응해 DMG를 GitHub 릴리스에 첨부한다. 저장소 비밀값에 든 인증서로 앱을 서명하고, 비밀값이 없으면 릴리스를 만들지 않는다.
- 릴리스 노트 스크립트 `scripts/release-notes.sh`. 릴리스 본문을 What's New, Download, Install 세 구역으로 만든다.
- 인증서 생성 스크립트 `scripts/create-signing-cert.sh`. 로그인 키체인에 자체 서명 코드 서명 인증서 `Sidecar Pivot Local Signing`을 만든다. 인증서가 이미 있으면 아무것도 하지 않는다.

### Changed

- 빌드 스크립트는 자체 서명 인증서가 있으면 그 인증서로 서명한다. 이때 서명의 요구 조건은 번들 식별자와 인증서로 정해진다. 다시 빌드해도 화면 기록 권한이 유지된다. 인증서가 없으면 ad-hoc 서명한다.

### Fixed

- 커서 속도 보정이 켜져 있을 때 세로 화면 안의 커서가 왼쪽 위로 밀려나는 문제를 고쳤다. macOS는 프로그램이 옮긴 커서를 정수 좌표에 놓는다. 보정은 이제 정수 좌표로만 커서를 옮기고, 버린 소수 부분을 다음 이동에 더한다.
- 커서 속도 보정이 켜져 있을 때 세로 화면 안의 커서가 0.25초씩 멈추며 끊겨 움직이는 문제를 고쳤다. macOS는 프로그램이 커서를 옮기면 그 뒤 0.25초 동안 마우스 입력을 무시한다. 보정은 이제 이 억제 시간을 0으로 맞춘다.

## [1.0.0] - 2027-01-01

### Added

- 세로 가상 디스플레이. 앱은 Sidecar 화면의 가로와 세로를 맞바꾼 HiDPI 가상 디스플레이를 만든다.
- 회전 출력. 앱은 가상 디스플레이를 캡처하고 90도 돌려 Sidecar 화면의 전체 화면 창에 그린다.
- 회전 방향 설정. 시계 방향 90도와 반시계 방향 90도 중에서 고른다. 기본값은 시계 방향이다.
- 화면 배치. 앱은 세로 화면을 Sidecar 화면이 있던 자리에 둔다. 세로 모드를 끄면 배치가 원래대로 돌아온다.
- 커서 이탈 방지. 앱은 Sidecar 화면을 세로 화면의 모서리에만 닿게 옮긴다. 커서가 Sidecar 화면에 들어오면 가장 가까운 다른 화면으로 옮긴다.
- 커서 속도 보정. 세로 화면 위의 커서 이동 배율을 1배에서 4배까지 0.25 단위로 고른다. 기본값은 1배이고, 이때는 보정하지 않는다.
- 메뉴바 메뉴. 세로 모드 켜기와 끄기, 회전 방향 선택, 종료를 제공한다.
- 제어 창. 앱을 실행하거나 다시 실행하면 커서가 있는 화면에 뜬다. 세로 모드 스위치, 회전 방향, 커서 속도, 종료 버튼을 담는다.
- 실행 인자 `--enable`. 실행 직후 세로 모드를 켠다. 이때는 제어 창을 띄우지 않는다.
- 실행 인자 `--no-capture`. 화면 기록 권한 확인과 캡처를 건너뛴다. 화면 배치만 진단할 때 쓴다.
- 빌드 스크립트 `scripts/build-app.sh`. SwiftPM 릴리스 빌드를 `build/SidecarPivot.app`으로 조립하고 ad-hoc 서명한다.

### Known Issues

- 앱은 아이패드의 터치와 Apple Pencil 입력을 세로 화면으로 전달하지 않는다.
- 앱은 비공개 API `CGVirtualDisplay`를 쓴다. macOS 업데이트 뒤에 동작하지 않을 수 있다. 동작을 확인한 버전은 macOS 27.2.1이다.
- ad-hoc 서명은 빌드마다 코드 해시가 바뀐다. 다시 빌드하면 화면 기록 권한을 다시 허용해야 한다.
- 앱은 세로 모드를 켜기 전에 Sidecar 화면에 있던 창을 옮기지 않는다. 그 창은 출력 창 뒤에 남는다.
- Sidecar 연결이 끊기면 세로 모드가 꺼진다. 다시 연결해도 자동으로 켜지지 않는다.
- 커서 속도 보정은 펜 태블릿처럼 절대 좌표를 쓰는 입력 장치에서 확인하지 않았다.

[Unreleased]: https://github.com/tylee-yeonge/sidecar-pivot/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/tylee-yeonge/sidecar-pivot/releases/tag/v1.1.0
[1.0.0]: https://github.com/tylee-yeonge/sidecar-pivot/releases/tag/v1.0.0
