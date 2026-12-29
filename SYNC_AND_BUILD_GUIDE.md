# CardFlow 2027 — 웹 앱(PWA) · iPhone · iPad · Windows 동기화 및 배포 가이드

## 1. Zero-Server 개인 데이터 보호 원칙
- **외부 앱 서버에 데이터를 저장하지 않습니다.**
- **클라우드 전용 저장 모드**를 켜두면(웹 앱 기본값 ON) 브라우저/기기에도 금융 데이터를 남기지 않고, 오직 본인이 로그인한 **Google Drive(`appDataFolder`)** 및/또는 **OneDrive(`AppFolder`)** 에만 실시간 저장·병합됩니다.
- 친구에게 웹 앱 링크나 실행 파일을 공유해도 **각자 로그인한 본인의 Google Drive / OneDrive에만 분리 저장**됩니다.

---

## 2. Google Drive 실시간 동기화 설정 (웹 앱 · 전 기기 공통, 무료)

1. [Google Cloud Console](https://console.cloud.google.com/apis/credentials) 접속 → 프로젝트 생성(무료)
2. **API 및 서비스 → 라이브러리** → **Google Drive API** 검색 후 **사용(Enable)** 클릭
3. **OAuth 동의 화면(OAuth consent screen)**:
   - User Type: **외부(External)** 선택 → 앱 이름 `CardFlow 2027` 입력
   - 범위(Scopes)에 `.../auth/drive.appdata`, `.../auth/userinfo.email` 추가
   - **테스트 사용자**에 본인과 친구의 Gmail 주소 추가 *(또는 앱 게시)*
4. **사용자 인증 정보 → + 사용자 인증 정보 만들기 → OAuth 클라이언트 ID**:
   - 애플리케이션 유형: **웹 애플리케이션(Web application)**
   - **승인된 자바스크립트 원본**: `https://dailyshiny45-stack.github.io`
   - **승인된 리다이렉트 URI**: 앱의 **드라이브 동기화** 탭 상단에 표시된 URI 그대로 붙여넣기  
     (예: `https://dailyshiny45-stack.github.io/cardflow-2027/`)
5. 발급된 **클라이언트 ID**(`xxxx.apps.googleusercontent.com`)를 앱의 **드라이브 동기화 → Google Drive** 칸에 입력 → **저장 → Google 로그인**!

---

## 3. OneDrive 실시간 동기화 설정 (웹 앱 · iPhone · iPad · Windows 전 기기 공통, 무료)

1. [Microsoft Entra 관리 센터](https://entra.microsoft.com) → **ID → 애플리케이션 → 앱 등록 → 새 등록**
2. 설정값:
   - **이름**: `CardFlow 2027`
   - **지원되는 계정 유형**: `모든 조직 디렉터리의 계정 및 개인 Microsoft 계정` (또는 `개인 Microsoft 계정만`)
3. **인증(Authentication) → 플랫폼 추가**:
   - **단일 페이지 애플리케이션(SPA)** 추가 → 앱의 **드라이브 동기화** 탭에 표시된 웹 URI 등록  
     (예: `https://dailyshiny45-stack.github.io/cardflow-2027/`)
   - 네이티브 앱도 함께 쓰려면 **모바일 및 데스크톱 애플리케이션** 추가 → 아래 2개 등록:
     - `http://127.0.0.1:48291/callback` *(Windows 네이티브 앱)*
     - `cardflow2027://auth/onedrive` *(iPhone/iPad 네이티브 앱)*
4. **API 사용 권한**: Microsoft Graph → 위임된 권한 → `Files.ReadWrite.AppFolder`, `User.Read`, `offline_access` 확인
5. 발급된 **애플리케이션(클라이언트) ID**를 앱의 **드라이브 동기화 → OneDrive** 칸에 입력 → **저장 → Microsoft 로그인**!

---

## 4. 아이폰 · 아이패드 · Windows에서 웹 앱(PWA) 바로 설치해 쓰기
1. **아이폰 / 아이패드 (Safari)**:
   - 배포된 웹 URL 접속 → 하단 **공유 버튼(□↑) → 홈 화면에 추가**
   - 홈 화면에 일반 앱처럼 아이콘이 생기며 전체 화면으로 실행됩니다.
2. **Windows (Chrome / Edge)**:
   - 배포된 웹 URL 접속 → 주소창 오른쪽 **앱 설치 아이콘** 클릭 → 바탕화면/시작 메뉴 앱으로 고정
3. **네이티브 앱(`.exe` / `.ipa`)**:
   - GitHub **Releases** 페이지에서 `CardFlow2027-Windows-x64.zip` 및 `CardFlow2027-iOS-Unsigned.ipa`도 계속 자동 빌드됩니다.
