# Sidecar 세로 모드 Implementation Plan

> 작성일: 2027-01-01
> 대상: 신규 macOS 메뉴바 앱 `SidecarPivot` (SwiftPM 패키지, 타깃 4개)
> 사유: macOS 27.2.1은 Sidecar 화면의 회전을 지원하지 않는다. 세로 가상 디스플레이를 회전 출력하는 앱으로 우회한다.
> Spec: 없음. 설계 판단이 얇아 결정 근거를 §0 표에 직접 적는다.

> 체크박스(`- [ ]`)로 진행을 추적한다. 각 Task는 검증 Step과 커밋 Step으로 끝난다.

**Goal:** 아이패드를 세로로 세워도 맥 화면이 똑바로 보이게 한다. 가로로만 인쇄하는 프린터에 세로 문서를 옆으로 눕혀 인쇄하고, 나온 종이를 돌려서 읽는 것과 같다. Phase 1이 끝나면 메뉴바와 제어 창에서 세로 모드를 켜고 끌 수 있다.

| 비유 | 실제 용어 |
|---|---|
| 가로로만 인쇄하는 프린터 | Sidecar 화면 |
| 세로 문서 | 세로 가상 디스플레이 |
| 옆으로 눕혀 인쇄 | 회전 출력 |
| 종이를 돌려서 읽는다 | 아이패드를 세로로 세운다 |

비유와 다른 점: 인쇄는 한 번 한다. 이 앱은 초당 최대 60번 화면을 다시 그린다.

**Architecture:** 앱은 Sidecar 화면의 가로와 세로를 맞바꾼 가상 디스플레이를 만든다. 앱은 그 화면을 캡처하고 90도 돌려 Sidecar 화면의 전체 화면 창에 그린다. Sidecar 화면은 커서가 들어가지 못하는 자리로 옮긴다.

```mermaid
flowchart LR
    A["세로 가상<br/>디스플레이"] -->|"화면 프레임"| B["캡처<br/>(ScreenCaptureKit)"]
    B -->|"IOSurface"| C["회전 레이어<br/>(90도)"]
    C -->|"가로 픽셀"| D["출력 창<br/>(Sidecar 화면)"]
    D -->|"AirPlay"| E["아이패드"]
```

**Tech Stack:** Swift 6.4.2 (언어 모드 5), SwiftPM, AppKit, ScreenCaptureKit, Core Animation, Swift Testing. Xcode 없이 Command Line Tools로 빌드한다.

**Note on verification:** 자동 테스트는 좌표 계산만 확인한다. 화면 생성, 배치, 창은 실행 후 디스플레이 목록과 창 목록으로 확인한다. 회전된 화면이 똑바로 보이는지와 커서의 체감은 사용자가 아이패드에서 확인한다.

이 문서의 좌표는 예시 구성의 값이다. 예시 구성에서 메인 화면은 (0, 0, 1920, 1080)이고 Sidecar 화면은 메인 화면의 오른쪽 (1920, 298, 1349, 1011)에 있다. 단위는 포인트다.

## 0. 확정된 결정

| # | 항목 | 결정 | 근거 |
|---|---|---|---|
| 1 | 가상 디스플레이 API | 비공개 클래스 `CGVirtualDisplay`를 쓴다 | 공개 대안인 DriverKit 확장은 Apple이 부여하는 entitlement가 필요하다. macOS 27.2.1 런타임에 클래스 4개가 있다 |
| 2 | Sidecar 직접 회전 | 쓰지 않는다 | `MPDisplay canChangeOrientation`이 Sidecar 화면에서 false를 돌려준다 |
| 3 | 모드 선언 | 포인트 크기(1011x1349)로 선언하고 `hiDPI = 1`을 준다 | 이렇게 선언하면 2022x2698 픽셀 모드가 잡힌다. 픽셀 크기로 선언하면 1배 모드(1011x1350)가 잡힌다 |
| 4 | 회전 렌더 | Core Animation 레이어를 90도 돌린다 | Command Line Tools에는 Metal 셰이더 컴파일러가 없다. IOSurface를 레이어 내용으로 넣으면 복사가 없다 |
| 5 | 화면 배치 | 세로 화면을 Sidecar 화면 자리에 둔다. Sidecar 화면은 세로 화면의 모서리에만 닿게 둔다 | macOS가 모서리 배치 좌표 (2931, 1647)을 그대로 받아들인다 |
| 6 | 배치 적용 범위 | `CGCompleteDisplayConfiguration`에 `.forAppOnly`를 준다 | 앱이 끝나면 Sidecar 화면이 원래 좌표로 돌아온다. 앱이 비정상 종료해도 같다 |
| 7 | 배치 확인 | 배치를 요청한 뒤 실제 좌표를 읽는다. 요청과 다르면 최대 10번 다시 요청한다 | 가상 디스플레이가 생긴 직후에는 macOS가 자체 배치로 요청을 덮어쓴다. 한 번만 요청하면 두 번째로 켤 때 세로 화면이 메인 화면의 왼쪽에 남는다 |
| 8 | 커서 이탈 방지 | 모서리 배치에 더해, 출력 창에 커서가 들어오면 가장 가까운 다른 화면으로 옮긴다 | 추적 영역(`NSTrackingArea`)은 손쉬운 사용 권한이 필요 없다 |
| 9 | Sidecar 판별 | 제조사 번호 `0x6161706C`과 모델 번호 `0x69506164`로 찾는다 | 화면 이름은 시스템 언어에 따라 바뀐다 |
| 10 | 빌드와 서명 | SwiftPM으로 빌드하고 스크립트로 `.app`을 조립한다. 자체 서명 인증서가 있으면 그 인증서로 서명한다. 없으면 ad-hoc 서명한다 | Xcode 없이 빌드된다. 자체 서명 인증서는 Apple 개발자 계정이 필요 없다. 이 인증서로 서명하면 요구 조건이 번들 식별자와 인증서로 정해져 빌드마다 같다. ad-hoc 서명의 요구 조건은 코드 해시라서 빌드마다 바뀐다 |
| 11 | 코드 스타일 | Swift 관례(lowerCamelCase, 같은 줄 중괄호)를 쓴다. 주석은 한국어로 쓴다 | AppKit 프로토콜 메서드가 camelCase라 다른 규칙과 섞이면 이름이 두 가지가 된다 |
| 12 | 조작 경로 | 메뉴바 메뉴에 더해 제어 창을 둔다. 제어 창은 앱을 실행하거나 다시 실행하면 커서가 있는 화면에 뜬다 | 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 화면 밖 좌표에 둔다. 세로 화면의 메뉴바는 폭이 1011포인트다 |
| 13 | 회전 방향 | 시계 방향 90도와 반시계 방향 90도 중에서 고른다. 기본값은 시계 방향이다 | 아이패드를 세우는 방향은 거치 방식에 따라 다르다 |
| 14 | 커서 속도 보정 | 커서 위치를 1/120초마다 읽는다. 세로 화면 안에서 움직였으면 그 거리의 (배율 - 1)배만큼 커서를 더 보낸다 | macOS는 모든 화면에서 커서를 같은 포인트 수만큼 움직인다. 아이패드는 같은 길이 안에 포인트가 더 촘촘해서 커서가 느리게 보인다. 위치를 읽고 쓰는 방식은 권한이 필요 없다 |

## 0.1 이 계획이 보장하지 않는 것

- macOS 업데이트 뒤에도 `CGVirtualDisplay`가 동작한다는 보장은 없다.
- 지연을 측정하지 않았다. 쓸 만한 수준인지는 사용자가 판단한다.
- Phase 1은 아이패드의 터치와 펜슬 입력을 세로 화면으로 전달하지 않는다.
- 서명 인증서가 없는 환경에서는 ad-hoc 서명한다. 이때는 다시 빌드하면 화면 기록 권한을 다시 허용해야 한다.
- 자체 서명 인증서로 서명한 빌드가 화면 기록 권한을 이어받는지는 확인하지 못했다.
- 앱은 세로 모드를 켜기 전에 Sidecar 화면에 있던 창을 옮기지 않는다. 그 창은 출력 창 뒤에 남는다.
- 활성 디스플레이가 3개 이상이면 모서리 배치가 다른 화면과 겹칠 수 있다. 이때는 macOS가 좌표를 고친다.
- DRM 영상은 캡처되지 않을 수 있다. 확인하지 못했다.
- 커서 속도 보정은 실제 마우스로 움직일 때의 체감을 확인하지 못했다. 펜 태블릿처럼 절대 좌표를 쓰는 장치에서도 확인하지 못했다.

## Global Constraints

- 비공개 API는 `CGVirtualDisplay` 계열만 쓴다.
- 손쉬운 사용 권한을 쓰지 않는다.
- 앱은 Sidecar 연결과 해제를 하지 않는다. 사용자가 연결한다.
- 미러링 설정을 바꾸지 않는다. 활성 디스플레이 목록만 다룬다.
- 커밋과 푸시는 사용자가 요청할 때만 한다.
- README를 만들지 않는다.
- 문서에 개인 환경의 장치 이름을 적지 않는다.

---

## Phase 1: 세로 출력 (1.0.0)

### Task 1-1: 패키지 골격과 비공개 API 헤더

**Files:**
- Create: `Package.swift`
- Create: `.gitignore`
- Create: `Sources/CGVirtualDisplayPrivate/include/CGVirtualDisplayPrivate.h`
- Create: `Sources/CGVirtualDisplayPrivate/CGVirtualDisplayPrivate.m`

**Interfaces:** 모듈 `CGVirtualDisplayPrivate`. 클래스 `CGVirtualDisplay`, `CGVirtualDisplayDescriptor`, `CGVirtualDisplaySettings`, `CGVirtualDisplayMode`.

- [x] **Step 1: `Package.swift`를 쓴다**

타깃은 `CGVirtualDisplayPrivate`(Objective-C 헤더), `PivotCore`(좌표 계산), `SidecarPivot`(실행 파일), `PivotCoreTests`다. 플랫폼은 macOS 14 이상이다.

- [x] **Step 2: 헤더를 쓴다**

런타임에서 읽은 시그니처를 그대로 선언한다. `width`, `height`, `hiDPI`, `maxPixelsWide`, `maxPixelsHigh`, `vendorID`, `productID`, `serialNum`은 `unsigned int`다. `refreshRate`는 `double`이다.

- [x] **Step 3: 검증 — Task 1-6에서 패키지 전체를 빌드한다**

이 Task의 커밋만으로는 빌드되지 않는다. `Package.swift`가 선언한 나머지 타깃의 소스가 Task 1-2부터 Task 1-6까지 차례로 들어온다.

- [x] **Step 4: Commit**

```bash
git add Package.swift .gitignore Sources/CGVirtualDisplayPrivate
git commit -m "chore: add package skeleton and private display header"
```

---

### Task 1-2: 좌표 계산 로직

**Files:**
- Create: `Sources/PivotCore/PivotGeometry.swift`
- Create: `Tests/PivotCoreTests/PivotGeometryTests.swift`

**Interfaces:**
- `SidecarIdentity.matches(vendor:model:) -> Bool`
- `PivotGeometry.portraitSize(of:) -> CGSize`
- `PivotGeometry.layout(sidecar:main:) -> PivotLayout` (`virtualOrigin`, `sidecarOrigin`)
- `PivotGeometry.nearestPoint(to:in:) -> CGPoint?`
- `PivotGeometry.cocoaFrame(for:primaryHeight:) -> CGRect`

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 테스트 | 입력 | 기대 결과 |
|---|---|---|
| 오른쪽 배치 | Sidecar가 메인의 오른쪽 | 세로 화면 (1920, 298), Sidecar (2931, 1647) |
| 왼쪽 배치 | Sidecar (-1349, 0) | 세로 화면 (-1011, 0), Sidecar (-2360, 1349) |
| 위쪽 배치 | Sidecar (0, -1011) | 세로 화면 (0, -1349), Sidecar (1011, -2360) |
| 아래쪽 배치 | Sidecar (0, 1080) | 세로 화면 (0, 1080), Sidecar (1011, 2429) |
| 커서 밀어내기 | 점 (2931, 1647), 화면 2개 | (2930, 1646) |
| Cocoa 좌표 변환 | (2931, 1647, 1349, 1011), 높이 1080 | (2931, -1578, 1349, 1011) |

- [x] **Step 2: 실패를 확인한다**

```bash
swift test
```

기대 출력: `PivotCore`의 소스가 없어 패키지 로드가 실패한다.

- [x] **Step 3: `PivotGeometry.swift`를 쓴다**

배치 규칙은 다음과 같다. Sidecar 화면이 메인 화면의 왼쪽에 있으면 세로 화면의 오른쪽 변을 Sidecar 화면의 오른쪽 변에 맞춘다. 그 밖에는 왼쪽 변을 맞춘다. Sidecar 화면이 메인 화면의 위에 있으면 아래 변을 맞춘다. 그 밖에는 위 변을 맞춘다. Sidecar 화면은 세로 화면에서 메인 화면의 반대쪽 모서리에 둔다.

- [x] **Step 4: 검증 — 테스트를 통과시킨다**

```bash
swift test
```

기대 출력: 모든 테스트가 통과한다. 첫 실행이 `TestingMacros` 플러그인 오류로 실패하면 같은 명령을 다시 실행한다.

- [x] **Step 5: Commit**

```bash
git add Sources/PivotCore Tests/PivotCoreTests
git commit -m "feat: add display layout geometry"
```

---

### Task 1-3: 가상 디스플레이와 배치 적용

**Files:**
- Create: `Sources/SidecarPivot/VirtualDisplay.swift`
- Create: `Sources/SidecarPivot/DisplayControl.swift`

**Interfaces:**
- `VirtualDisplay(pointSize:sizeInMillimeters:)`, `displayID`, `pixelSize`
- `DisplayControl.activeDisplays()`, `sidecarDisplay()`, `setOrigins(_:)`, `waitUntil(timeout:_:)`

- [x] **Step 1: `VirtualDisplay.swift`를 쓴다**

`autoreleasepool` 안에서 만든다. 풀 밖에서 만들면 참조를 놓아도 화면이 남는다. 식별 번호는 제조사 `0x5350`, 제품 `0x5056`, 일련번호 1이다. 물리 크기는 Sidecar 화면의 `CGDisplayScreenSize`를 맞바꾼 값이다.

- [x] **Step 2: `DisplayControl.swift`를 쓴다**

`setOrigins`는 한 번의 설정 트랜잭션으로 여러 화면의 원점을 바꾼다. 적용 범위는 `.forAppOnly`다.

- [x] **Step 3: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 세로 화면이 (1920, 298, 1011, 1349)에 2022x2698 픽셀로 생긴다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/VirtualDisplay.swift Sources/SidecarPivot/DisplayControl.swift
git commit -m "feat: create portrait virtual display and arrange displays"
```

---

### Task 1-4: 캡처와 회전 출력 창

**Files:**
- Create: `Sources/SidecarPivot/ScreenCapture.swift`
- Create: `Sources/SidecarPivot/ViewerWindow.swift`

**Interfaces:**
- `ScreenCapture.start(displayID:pixelSize:)`, `stop()`, `onFrame`, `onStopped`
- `ViewerWindow(frame:angle:)`, `show(_:)`, `fit(to:)`, `setAngle(_:)`, `onCursorEntered`

- [x] **Step 1: `ScreenCapture.swift`를 쓴다**

스트림 설정은 픽셀 크기 2022x2698, 최소 프레임 간격 1/60초, 픽셀 형식 BGRA, 커서 표시, 큐 깊이 3이다. 상태가 `complete`인 프레임만 넘긴다. 프레임은 메인 큐에서 넘긴다.

- [x] **Step 2: `ViewerWindow.swift`를 쓴다**

창은 테두리가 없다. 창 레벨은 `.screenSaver`다. 창은 key 창이 되지 않는다. 내용 레이어의 크기는 뷰의 가로와 세로를 맞바꾼 값이다. 레이어는 뷰 중앙에서 90도 회전한다. 출력 뷰는 추적 영역으로 커서 진입을 알린다. 추적 영역의 옵션은 `.mouseEnteredAndExited`, `.mouseMoved`, `.activeAlways`, `.inVisibleRect`다.

- [x] **Step 3: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 출력 창은 (2931, 1647, 1349, 1011)에 레벨 1000으로 뜬다. 화면 기록 권한을 허용하면 캡처가 오류 없이 시작된다. 아이패드에 세로 화면이 보인다. 사용자가 확인했다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/ScreenCapture.swift Sources/SidecarPivot/ViewerWindow.swift
git commit -m "feat: capture virtual display and render rotated output"
```

---

### Task 1-5: 세션과 커서 이탈 방지

**Files:**
- Create: `Sources/SidecarPivot/PivotSession.swift`

**Interfaces:** `PivotSession.start(direction:cursorGain:captureEnabled:)`, `stop()`, `setDirection(_:)`, `setCursorGain(_:)`, `isRunning`, `onStopped`

- [x] **Step 1: `PivotSession.swift`를 쓴다**

시작 순서는 권한 확인, Sidecar 화면 찾기, 가상 디스플레이 생성, 배치 적용, 출력 창 표시, 캡처 시작이다. 배치 적용은 실제 좌표가 요청과 같아질 때까지 0.5초 간격으로 최대 10번 요청한다. 커서가 출력 창에 들어오면 `PivotGeometry.nearestPoint`가 돌려준 점으로 커서를 옮긴다. 끝낼 때는 가상 디스플레이가 사라진 뒤 Sidecar 화면의 원점을 되돌린다. Sidecar 화면이 사라지면 세션을 끝낸다.

- [ ] **Step 2: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 시작과 종료를 세 번 반복했다. 매번 배치가 요청 좌표와 같고, 끄면 Sidecar 화면이 원래 좌표로 돌아온다. 커서를 밀어내는 동작은 실제 마우스 이동이 필요해 실행하지 못했다. 잔여 확인은 V5다.

- [x] **Step 3: Commit**

```bash
git add Sources/SidecarPivot/PivotSession.swift
git commit -m "feat: keep cursor out of the parked sidecar display"
```

---

### Task 1-6: 메뉴바 토글과 앱 번들

**Files:**
- Create: `Sources/SidecarPivot/main.swift`
- Create: `Sources/SidecarPivot/AppDelegate.swift`
- Create: `Resources/Info.plist`
- Create: `scripts/build-app.sh`

**Interfaces:** 실행 인자 `--enable`(실행 직후 세로 모드를 켠다), `--no-capture`(캡처와 권한 확인을 건너뛴다. 진단용이다).

- [x] **Step 1: 메뉴를 쓴다**

메뉴 항목은 "세로 모드"(체크 표시)와 "종료"다.

- [x] **Step 2: `Info.plist`와 빌드 스크립트를 쓴다**

번들 식별자는 `io.github.tylee-yeonge.sidecar-pivot`이다. `LSUIElement`는 true다.

- [x] **Step 3: 검증 — 캡처 없이 실행한다**

```bash
scripts/build-app.sh
build/SidecarPivot.app/Contents/MacOS/SidecarPivot --enable --no-capture
```

기대 결과: 세로 화면이 (1920, 298, 1011, 1349)에 생긴다. Sidecar 화면이 (2931, 1647)로 옮겨진다. 출력 창이 Sidecar 화면 전체를 덮는다. 앱을 끝내면 Sidecar 화면이 (1920, 298)로 돌아온다.

진행 상황 (2027-01-01): 기대 결과와 같다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/main.swift Sources/SidecarPivot/AppDelegate.swift Resources scripts
git commit -m "feat: add menu bar toggle and app bundle script"
```

---

### Task 1-7: 회전 방향 설정

**Files:**
- Modify: `Sources/PivotCore/PivotGeometry.swift`
- Modify: `Tests/PivotCoreTests/PivotGeometryTests.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`

**Interfaces:** `RotationDirection`(`clockwise`, `counterclockwise`), `PivotGeometry.rotationAngle(for:) -> CGFloat`. 설정은 `UserDefaults` 키 `rotationDirection`에 원시값 문자열로 저장한다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

시계 방향의 각도는 -π/2다. 반시계 방향의 각도는 π/2다. 모르는 원시값은 nil이 된다.

- [x] **Step 2: 회전 방향을 구현한다**

시계 방향은 화면을 시계 방향으로 90도 돌려 그린다. 이때 아이패드는 반시계 방향으로 돌려 세운다. 메뉴에 "회전 방향" 하위 메뉴를 둔다. 실행 중에 방향을 바꾸면 출력 창에 곧바로 반영한다.

- [ ] **Step 3: 검증 — 테스트를 통과시킨다**

진행 상황 (2027-01-01): 테스트가 통과한다. 두 방향이 아이패드에서 바르게 보이는지는 확인하지 못했다. 잔여 확인은 V8이다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: add rotation direction setting"
```

---

### Task 1-8: 제어 창

**Files:**
- Create: `Sources/SidecarPivot/ControlPanel.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`

**Interfaces:** `ControlPanel.show()`, `update(isRunning:isBusy:direction:cursorGain:)`, `onTogglePivot`, `onSelectDirection`, `onChangeCursorGain`

- [x] **Step 1: `ControlPanel.swift`를 쓴다**

창은 세로 모드 스위치, 회전 방향 선택, 커서 속도 슬라이더, 종료 버튼을 담는다. 창 제목에 버전을 붙인다. 창은 커서가 있는 화면의 가운데에 뜬다. 창을 닫아도 앱은 끝나지 않는다.

- [x] **Step 2: 실행과 재실행에 창을 연결한다**

앱은 `--enable` 없이 실행되면 창을 띄운다. 실행 중인 앱을 다시 실행하면(`applicationShouldHandleReopen`) 창을 다시 띄운다.

- [ ] **Step 3: 검증 — 창이 뜨는지 확인한다**

```bash
open build/SidecarPivot.app
```

진행 상황 (2027-01-01): 실행하면 창 목록에 제어 창이 나온다. 다시 실행하면 로그에 `control panel shown on reopen`이 남는다. 창의 컨트롤로 세로 모드를 켜고 끄는 동작은 확인하지 못했다. 잔여 확인은 V7이다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: show control window on launch instead of cursor menu"
```

---

### Task 1-9: 커서 속도 보정

**Files:**
- Create: `Sources/PivotCore/CursorGain.swift`
- Create: `Tests/PivotCoreTests/CursorGainTests.swift`
- Create: `Sources/SidecarPivot/CursorBooster.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/ControlPanel.swift`

**Interfaces:**
- `PivotGeometry.boostedPoint(previous:current:gain:virtual:others:) -> CGPoint?`
- `CursorBooster.start(virtualID:sidecarID:gain:)`, `stop()`, `setGain(_:)`
- 설정은 `UserDefaults` 키 `cursorGain`에 저장한다. 범위는 1배에서 4배까지 0.25 단위이고 기본값은 1배다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 테스트 | 입력 | 기대 결과 |
|---|---|---|
| 배율 1 | 세로 화면 안에서 10포인트 이동, 배율 1 | nil |
| 이동 없음 | 같은 위치, 배율 2 | nil |
| 화면 진입 | 직전 위치가 메인 화면, 배율 2 | nil |
| 순간 이동 | 600포인트 이동, 배율 2 | nil |
| 안쪽 이동 | (2390, 904)에서 (2400, 900), 배율 2.5 | (2415, 894) |
| 옆 화면으로 | (1935, 600)에서 (1925, 600), 배율 2 | (1915, 600) |
| 끝에서 멈춤 | (2915, 1630)에서 (2925, 1640), 배율 3 | (2930, 1646) |

- [x] **Step 2: 계산과 보정을 구현한다**

`CursorBooster`는 전용 큐에서 1/120초마다 커서 위치를 읽는다. 직전 위치와 현재 위치가 모두 세로 화면 안이면 `boostedPoint`가 돌려준 점으로 커서를 옮긴다. 배율이 1이면 타이머를 돌리지 않는다. 한 번에 300포인트보다 멀리 움직인 경우는 보정하지 않는다.

- [ ] **Step 3: 검증 — 이동 거리를 비교한다**

진행 상황 (2027-01-01): 세로 화면 안에서 커서를 5포인트씩 10번 옮기는 프로그램으로 확인했다. 이동 거리는 보정 없이 50포인트, 2배에서 100포인트, 3배에서 150포인트다. 실제 마우스로 움직일 때의 체감은 확인하지 못했다. 잔여 확인은 V9다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: add cursor speed gain for the portrait display"
```

---

### Task 1-10: 릴리스 1.0.0

**Files:**
- Create: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.0.0으로)
- Create: `docs/superpowers/plans/2027-01-01-portrait-mode.md`

- [x] **Step 1: `CHANGELOG.md`를 쓴다**

형식은 Keep a Changelog 1.1.0이다. 버전 번호의 원본은 `Info.plist`다.

- [x] **Step 2: 검증 — 빌드하고 테스트한다**

```bash
swift test
scripts/build-app.sh
```

진행 상황 (2027-01-01): 테스트 19개가 통과한다. 번들의 버전은 1.0.0이다.

- [x] **Step 3: Commit과 태그**

```bash
git add docs
git commit -m "docs: add portrait mode implementation plan"
git add CHANGELOG.md Resources/Info.plist
git commit -m "chore: release 1.0.0"
git tag -a v1.0.0 -m "v1.0.0"
```

---

### Phase 1 검증

- [x] V1: `swift test`가 통과한다.
- [x] V2: 세로 모드를 켜면 세로 화면과 출력 창이 Task 1-6 Step 3의 좌표에 생긴다.
- [x] V3: 세로 모드를 끄면 가상 디스플레이가 사라지고 Sidecar 화면이 원래 좌표로 돌아온다.
- [x] V4: 화면 기록 권한을 허용한 뒤 아이패드에 회전된 화면이 보인다.
- [ ] V5: 커서가 Sidecar 화면으로 넘어가지 않는다. 사용자가 확인한다.
- [ ] V6: 지연이 쓸 만한 수준이다. 사용자가 판단한다.
- [ ] V7: 제어 창의 스위치로 세로 모드를 켜고 끌 수 있다. 사용자가 확인한다.
- [ ] V8: 회전 방향을 바꾸면 화면이 반대로 돈다. 사용자가 확인한다.
- [ ] V9: 커서 속도 배율을 올리면 세로 화면 위의 커서가 자연스럽게 빨라진다. 사용자가 확인한다.

---

## Phase 2: 서명, 입력 전달, 복구 (진행 중)

### Task 2-1: 자체 서명 인증서로 서명

**Files:**
- Create: `scripts/create-signing-cert.sh`
- Modify: `scripts/build-app.sh`
- Modify: `CHANGELOG.md`

**Interfaces:** 인증서 이름 `Sidecar Pivot Local Signing`. 두 스크립트가 이 이름으로 인증서를 찾는다.

- [x] **Step 1: 인증서 생성 스크립트를 쓴다**

스크립트는 RSA 2048비트 키와 유효 기간 10년의 인증서를 만든다. 인증서의 확장은 `CA:false`, `digitalSignature`, `codeSigning`이다. 스크립트는 키와 인증서를 로그인 키체인에 넣고 `codesign`을 키의 허용 프로그램으로 등록한다. 개인 키 파일은 임시 폴더에만 두고 끝나면 지운다. 인증서가 이미 있으면 아무것도 하지 않는다.

- [x] **Step 2: 인증서를 만든다**

```bash
scripts/create-signing-cert.sh
```

기대 출력: `인증서를 만들었다: Sidecar Pivot Local Signing`

- [x] **Step 3: 빌드 스크립트를 고친다**

`security find-identity -p codesigning`의 출력에 인증서 이름이 있으면 그 인증서로 서명한다. 없으면 ad-hoc 서명하고 인증서 생성 스크립트를 안내한다.

- [x] **Step 4: 검증 — 두 번 빌드해 요구 조건을 비교한다**

```bash
scripts/build-app.sh
codesign -d -r- build/SidecarPivot.app
```

기대 출력: 두 빌드 모두 `identifier "io.github.tylee-yeonge.sidecar-pivot" and certificate leaf = H"..."`이고 값이 같다.

진행 상황 (2027-01-01): 두 빌드의 요구 조건이 같다. 코드 해시가 다른 별도 실행 파일을 같은 인증서로 서명해도 요구 조건의 인증서 부분이 같다. 서명 단계에서 macOS가 키체인 접근을 묻는 창을 띄울 수 있다. 빌드는 그 결정을 기다린다.

- [ ] **Step 5: 검증 — 권한이 유지되는지 확인한다**

화면 기록 권한을 허용한다. 다시 빌드하고 실행한다. 권한 안내 없이 세로 모드가 켜지면 통과다. 사용자가 확인한다.

- [x] **Step 6: Commit**

```bash
git add scripts CHANGELOG.md docs
git commit -m "build: sign with a self-signed certificate when available"
```

### 착수 전 항목 (Draft)

Phase 1 검증 V5-V9를 통과하면 세부화한다.

- [ ] 터치와 펜슬 좌표를 회전 변환해 세로 화면으로 전달한다. 손쉬운 사용 권한이 필요하다.
- [ ] Sidecar가 다시 연결되거나 맥이 잠에서 깨면 세로 모드를 복구한다.
- [ ] 캡처부터 출력까지의 지연을 측정한다.

## Self-Review

**Spec coverage:** spec이 없다. §0의 결정 14개는 Task 1-1(결정 1, 10, 11), Task 1-2(결정 5, 9), Task 1-3(결정 3, 6), Task 1-4(결정 4), Task 1-5(결정 7, 8), Task 1-7(결정 13), Task 1-8(결정 12), Task 1-9(결정 14)에 대응한다. 결정 2는 구현이 없다.

**Placeholder scan:** TBD와 TODO가 없다. 미완 항목은 체크박스로 추적한다.

**Type consistency:** `PivotLayout`의 좌표와 `boostedPoint`의 좌표는 Core Graphics 전역 좌표(왼쪽 위 원점)다. `cocoaFrame`만 AppKit 좌표(왼쪽 아래 원점)를 돌려준다. 출력 창의 프레임은 `cocoaFrame`의 결과만 쓴다.
