# CardFlow 2027 (iPhone · iPad · Windows)

개인용 카드 결제 분석 · 2027 목돈/마통 300만 플래너 · 월 고정지출 분류 · 통장 입금 관리 · iCloud & OneDrive 실시간 동기화 Flutter 앱입니다.

## 빠른 다운로드 (개발 도구 설치 없이 실행)
저장소 오른쪽 **Releases** (또는 **Actions → Artifacts**)에서 최신 빌드 파일을 받으세요.

1. **Windows PC**: `CardFlow2027-Windows-x64.zip` 다운로드 → 압축 해제 → `cardflow_2027.exe` 실행
   - `cardflow_2027.exe`만 따로 꺼내지 말고 압축이 풀린 폴더 전체를 유지하세요.
2. **iPhone / iPad**:
   - **Mac이 있는 경우**: `ios/Runner.xcworkspace`를 Xcode로 열어 실기기 실행 또는 TestFlight 배포
   - **Windows만 있는 경우**: `CardFlow2027-iOS-Unsigned.ipa` 다운로드 후 **Sideloadly** 또는 **AltStore**로 설치

## iPhone · iPad · Windows 실시간 동기화
상세 설정 방법은 [SYNC_AND_BUILD_GUIDE.md](SYNC_AND_BUILD_GUIDE.md)를 참고하세요.
- **OneDrive 실시간 동기화 (전 기기 공통 추천)**: Microsoft Entra ID 무료 개인 계정 Client ID 연결 또는 Windows 로컬 OneDrive 폴더 감시
- **iCloud 실시간 동기화**: iPhone/iPad 네이티브 iCloud Drive (`NSMetadataQuery`) + Windows `iCloud for Windows` 폴더 감시
