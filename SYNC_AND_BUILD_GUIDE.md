# CardFlow 2027 — iPhone · iPad · Windows 동기화 및 빌드 가이드

## 1. 실시간 동기화 아키텍처 요약

CardFlow 2027은 **오프라인 우선(`Hive`) + 항목 단위 CRDT 병합(`SyncEnvelope`)** 구조로 동작합니다.  
iPhone, iPad, Windows에서 동시에 수정해도 항목별 최신 `updatedAt`과 삭제 마커(`tombstones`)로 안전하게 병합됩니다.

| 기기 조합 | 권장 실시간 동기화 방식 | 동작 원리 |
|---|---|---|
| **iPhone ↔ iPad** | **iCloud 실시간 동기화** | 네이티브 Swift `ICloudSyncPlugin` (`NSFileCoordinator` + `NSMetadataQuery`) |
| **iPhone / iPad ↔ Windows** | **OneDrive 실시간 동기화 (Microsoft Graph API)** | OAuth2 PKCE + AppFolder `ETag` 폴링(20초) + 수정 시 1.2초 디바운스 자동 푸시 |
| **Windows ↔ iPhone / iPad (iCloud)** | **iCloud for Windows 로컬 폴더 감시** | `%USERPROFILE%\iCloudDrive\CardFlow2027` 폴더 `Directory.watch()` |
| **Windows ↔ Windows (무설정)** | **OneDrive 로컬 폴더 감시** | `%OneDrive%\CardFlow2027` 폴더 `Directory.watch()` |

---

## 2. OneDrive 실시간 동기화 설정 (iPhone · iPad · Windows 전 기기 공통)

무료 개인 Microsoft 계정(Outlook/Hotmail/Live)으로 설정할 수 있습니다.

1. [Microsoft Entra 관리 센터](https://entra.microsoft.com) → **ID → 애플리케이션 → 앱 등록 → 새 등록**
2. 설정값 입력:
   - **이름**: `CardFlow 2027`
   - **지원되는 계정 유형**: `모든 조직 디렉터리의 계정 및 개인 Microsoft 계정` (또는 `개인 Microsoft 계정만`)
3. **인증(Authentication) → 플랫폼 추가**:
   - **모바일 및 데스크톱 애플리케이션** 추가 후 아래 2개 리다이렉트 URI 체크/등록:
     - `http://127.0.0.1:48291/callback` *(Windows 자동 로그인용)*
     - `cardflow2027://auth/onedrive` *(iPhone/iPad용)*
   - **공용 클라이언트 흐름 허용**: `예`
4. **API 사용 권한**: Microsoft Graph → 위임된 권한 → `Files.ReadWrite.AppFolder`, `User.Read`, `offline_access` 확인
5. 개요 페이지의 **애플리케이션(클라이언트) ID** 복사 → CardFlow 2027의 **드라이브 동기화** 탭에 붙여넣고 **저장 → Microsoft 로그인** 클릭!

> **Windows에서 Azure 등록 없이 바로 쓰려면**:  
> **드라이브 동기화 → 로컬 OneDrive 폴더** 버튼으로 PC의 `OneDrive` 안 폴더를 선택하면 즉시 실시간 폴더 감시가 시작됩니다.

---

## 3. iCloud 실시간 동기화 설정

### A. iPhone / iPad (Xcode)
1. Mac에서 `cardflow_2027/ios/Runner.xcworkspace` 열기
2. `Runner` 타깃 → **Signing & Capabilities**:
   - **Team**에 Apple Developer 계정 선택
   - **Bundle Identifier** 고유 값으로 설정 (예: `com.yourname.cardflow2027`)
   - **+ Capability → iCloud** 추가 → **iCloud Documents** 체크
   - 컨테이너 `iCloud.<Bundle Identifier>` 선택 (`ios/Runner/Runner.entitlements` 및 `Info.plist`에 기본 선언되어 있음)
3. 네이티브 iCloud 플러그인(`ICloudSyncPlugin`)은 `ios/Runner/AppDelegate.swift`에 내장되어 있어 별도 파일 추가 없이 Xcode에서 바로 빌드됩니다.
4. 기기 설정 → Apple ID → iCloud → iCloud Drive 활성화

### B. Windows PC (`iCloud for Windows`)
1. Microsoft Store에서 **iCloud** 설치 및 Apple ID 로그인 → **iCloud Drive** 켜기
2. CardFlow 2027(Windows) → **드라이브 동기화 → iCloud 폴더 지정**에서 `%USERPROFILE%\iCloudDrive\CardFlow2027` 선택 → **iCloud 실시간 동기화 활성화**

---

## 4. 선택적 확장: Firebase (Auth + Cloud Firestore)

`lib/services/sync/firebase_sync_adapter.dart`에 확장 어댑터가 준비되어 있습니다.
```bash
dart pub global activate flutterfire_cli
flutterfire configure
flutter pub add firebase_core firebase_auth cloud_firestore
```
설정 후 `users/{uid}/cardflow/state_v2` 문서의 `get()` / `set()` / `snapshots()`를 `FirebaseSyncAdapter`에 주입하면 Firestore 실시간 스트림도 함께 사용할 수 있습니다.

---

## 5. 빌드 및 배포 절차

### Mac에서 iPhone · iPad 실기기 및 TestFlight 빌드
1. 프로젝트 복사 후 의존성 설치:
   ```bash
   flutter pub get
   cd ios && pod install && cd ..
   ```
2. **iPhone / iPad Universal 확인**: Xcode → Runner → General → Supported Destinations에 `iPhone`과 `iPad`가 모두 포함됨 (`TARGETED_DEVICE_FAMILY = 1,2`)
3. **실기기 테스트**:
   ```bash
   flutter run --release -d <iPhone 또는 iPad 기기 ID>
   ```
4. **TestFlight 배포**:
   ```bash
   flutter build ipa --release
   ```
   생성된 `build/ios/ipa/cardflow_2027.ipa`를 **Transporter** 앱 또는 Xcode **Organizer (Product → Archive → Distribute App → TestFlight)**로 업로드합니다.

### Windows PC 실행 파일(`.exe`) 빌드
Windows 머신에서 Visual Studio 2022(**C++를 사용한 데스크톱 개발** 워크로드 포함) 설치 후:
```powershell
flutter pub get
flutter run -d windows
# 배포용 릴리즈 빌드
flutter build windows --release
```
빌드 결과물은 `build\windows\x64\runner\Release\cardflow_2027.exe`에 생성됩니다.
