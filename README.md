# 전국 맛·관광 대동여지도 — 독립 웹 버전 (`web/daedong-map/`)

피클 미니앱 `전국 맛·관광 대동여지도`(v27)의 디자인·기능을 그대로 옮긴 **독립 웹 버전 1차 구축본**입니다.
최종 목표: **GitHub Pages(새 전용 계정) + Supabase(새 전용 프로젝트) → 네이버·카카오 API 연결 → Google Play 출시(TWA/Capacitor)**.

## 0. 절대 안전·분리 철칙

- 기존 골프장 계정/저장소(`@chilpal7878-star`, `lake-golf-member`, `lake-golf-lesson`, Supabase `ycwupnkpbkvjnzvpdnex`)는 **절대 건드리지 않습니다**.
- 기존 피클 미니앱(`apps/korea-food-travel-map/`, `6989e372-a165-40ea-a58d-2003eea6541a`)은 **읽기/복사만** 했고 수정하지 않았습니다.
- 이 웹 버전은 아래 **전용 계정**만 씁니다.
  - GitHub: **`@chilpal78-alt`**
  - Supabase: **`https://dlsmnpvhcwwqeytwsukk.supabase.co`** (project ref `dlsmnpvhcwwqeytwsukk`)
- `config.js`에는 브라우저에 공개돼도 되는 값만 둡니다. **`service_role` 키, 비밀 API 키는 절대 넣지 않습니다.**

## 1. 파일 구성

| 파일 | 용도 |
|---|---|
| `index.html` | 독립 웹 메인 앱. 피클 미니앱 v27 디자인·기능 100% + 웹 업그레이드 |
| `map-data.js` | 행정구역 경계(16개 시·도, 256개 시·군·구) — v27 그대로 복사 |
| `places-data.js` | 장소 684곳(성남 360곳) — v27 그대로 복사 |
| `config.js` | 공개 설정 (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `NAVER_MAP_CLIENT_ID`, `NEARBY_API_BASE`, `APP_VERSION`, `ADMIN_PIN`) |
| `cloud.js` | `window.KFTM_CLOUD` — localStorage 우선 + Supabase 동기화 어댑터 |
| `admin.html` | 전용 관리자 페이지 (PIN 잠금 · 통계 · 장소 관리 · places-data.js 내보내기 · 제보 승인함) |
| `schema.sql` | `dlsmnpvhcwwqeytwsukk` 전용 PostgreSQL 스키마 (places / user_stamps / place_reports / api_cache / app_meta, RLS 포함) |
| `manifest.json` | PWA 매니페스트 (TWA/Capacitor 패키징 준비) |
| `icons/` | 앱 아이콘 (`icon.svg`, `icon-192.png`, `icon-512.png`) |

## 2. 웹 전용 업그레이드 (v27 대비)

1. **`네이버지도 열기 ↗`**: 모든 `네이버지도 복사` 버튼을 실제 `<a target="_blank" rel="noopener">` 링크(`https://map.naver.com/p/search/<상호>`)로 바꿈. 클릭하면 새 창에서 네이버지도 검색이 바로 열립니다(피클 미니앱 WebView에서는 막혔던 동작).
2. **지도 미리보기 훅**: 구글 지도 iframe 자리에 **NCP Maps Dynamic Map** 훅을 넣음.
   - `config.js`의 `NAVER_MAP_CLIENT_ID`가 비어 있으면 → Google Maps 임베드(`https://www.google.com/maps?q=lat,lng&z=15&output=embed`)로 자동 폴백.
   - 값을 넣으면 → `https://oapi.map.naver.com/openapi/v3/maps.js?ncpKeyId=...`를 불러와 네이버 동적 지도로 표시(실패 시 구글 임베드 폴백).
3. **방문 도장·별점·메모**: 로그인 없이 `localStorage`에 즉시 저장. `SUPABASE_ANON_KEY`를 채우면 `KFTM_CLOUD`가 Supabase 익명 세션으로 `user_stamps`와 자동 동기화.
4. **`주변` 탭 로컬 검색**: `NEARBY_API_BASE`가 비어 있으면 내장 `places-data.js` **684곳**을 내 위치(GPS) 또는 검색 지역(성남·동탄·부산 등) 기준 **반경 1/3/5/10/20km·전체** 거리순으로 즉시 검색. 좌표가 없는 장소는 해당 시·군·구 중심 좌표로 어림해 포함합니다.
   - `NEARBY_API_BASE`(Cloudflare Worker / Supabase Edge Function)를 넣으면 `주변`·`실시간 더 찾기`가 그 프록시의 `/nearby`, `/discover`를 호출해 실시간 네이버·카카오 결과와 합칩니다.
5. **실시간 더 찾기 로컬 폴백**: 프록시가 없을 때는 저장 장소에서 그 지역·분야를 골라 보여 줍니다(빈 화면 없음).
6. **PWA**: `manifest.json` 연결로 홈 화면 설치·TWA 패키징 준비.

## 3. 로컬에서 바로 열기

```bash
cd web/daedong-map
python3 -m http.server 8787
# 브라우저: http://localhost:8787/index.html   (관리자: /admin.html, 기본 PIN 1004)
```

- `file://`로 열어도 대부분 동작하지만, PWA·fetch·다운로드를 위해 로컬 서버를 권장합니다.

## 4. 설정 채우기 (`config.js`)

```js
window.KFTM_CONFIG = {
  SUPABASE_URL: "https://dlsmnpvhcwwqeytwsukk.supabase.co",
  SUPABASE_ANON_KEY: "",      // ← Supabase 프로젝트 → Settings → API → anon public 키
  NAVER_MAP_CLIENT_ID: "",    // ← 네이버 클라우드 플랫폼 → Maps → Dynamic Map → NCP Key ID
  NEARBY_API_BASE: "",        // ← 실시간 검색 프록시 URL (Worker / Edge Function)
  APP_VERSION: "web-v1",
  ADMIN_PIN: "1004"
};
```

> `ADMIN_PIN`은 화면 잠금용입니다. 실제 데이터 보호는 Supabase RLS가 담당합니다.

## 5. Supabase 적용 순서 (`dlsmnpvhcwwqeytwsukk`만)

1. Supabase 대시보드 → **SQL Editor** → `schema.sql` 전체 붙여넣기 → **Run**.
2. **Authentication → Sign In / Providers → Allow anonymous sign-ins** 켜기 (방문 도장·별점·메모 클라우드 동기화용).
3. 관리자 계정을 만들고 `app_metadata.role = 'admin'`으로 지정하면 `place_reports` 승인·반대와 `places` 쓰기 RLS가 열립니다.
4. Settings → API에서 `Project URL`과 `anon public` 키를 복사해 `config.js`에 넣기.
5. `places` 테이블 적재는 `admin.html`에서 내보낸 `places-data.js`를 service_role 스크립트/Edge Function으로 upsert (브라우저에는 service_role 금지).

## 6. GitHub Pages 배포 절차 (`@chilpal78-alt` 새 저장소)

1. `@chilpal78-alt`로 새 저장소 생성(예: `daedong-map`) — 기존 `lake-golf-*` 저장소와 무관하게.
2. `web/daedong-map/` 내용을 저장소 루트(또는 `docs/`)에 그대로 push.
3. 저장소 **Settings → Pages** → Source `Deploy from a branch` → `main` / `/ (root)` 선택.
4. 배포 URL 확인 (예: `https://chilpal78-alt.github.io/daedong-map/`).
5. `index.html`·`admin.html`·`config.js`가 같은 경로에 있으면 별도 빌드 없이 바로 동작합니다.
6. 관리자 페이지에서 장소 수정 → **⬇ places-data.js 내보내기** → 받은 파일로 저장소의 `places-data.js` 교체 → commit/push → 즉시 반영.

## 7. 필요한 무료 API 키 체크리스트

| API | 발급처 | 용도 | 무료 한도(참고) | 넣는 곳 |
|---|---|---|---|---|
| **네이버 클라우드 Dynamic Map** (NCP Key ID) | NAVER Cloud Platform → Maps → Dynamic Map | 네이버 동적 지도 미리보기 | 월 600만 건 무료 | `config.js` → `NAVER_MAP_CLIENT_ID` |
| **네이버 개발자 검색 API** (Local Search) | developers.naver.com → 애플리케이션 등록 | `주변` 실시간 맛집·명소 검색 | 일 25,000회(무료) | 프록시 Worker/Edge Function의 secret |
| **카카오 REST API** (Local) | developers.kakao.com → 내 애플리케이션 → REST API 키 | `주변` 실시간 장소·카테고리 검색 | 일 30만 건(무료) | 프록시 secret |
| **YouTube Data API v3** | Google Cloud Console → API 및 서비스 | 유튜브 맛집 발굴·채널 검증 | 일 10,000 unit(무료) | 프록시 secret |
| (선택) Google Maps Places | Google Cloud Console | 교차 검증 | 월 $200 크레딧 | 프록시 secret |

- 발급한 **비밀 키**는 절대 `web/daedong-map/` 정적 파일에 넣지 말고 Cloudflare Worker / Supabase Edge Function의 환경변수(secret)에만 둡니다.
- `NEARBY_API_BASE`에는 그 프록시의 공개 URL만 넣습니다. 프록시는 다음 경로를 제공해야 합니다.
  - `GET {base}/nearby?origin=&radius_m=&kind=&q=&value=&lat=&lng=` → `index.html`의 `nearSearch` 응답 형식
  - `GET {base}/discover?q=&cat=&lat=&lng=` → `index.html`의 `openDiscover` 응답 형식

## 8. 관리자 페이지(`admin.html`)

- PIN 잠금(기본 `1004`, `config.js`의 `ADMIN_PIN`).
- **대시보드**: 전체 장소 수, 시·도별 현황, 분야별(식사·관광·시장·숙박), 출처별(네이버·유튜브·둘 다·없음), 가성비 표시 수, **좌표 누락 점검**(누락 많은 시·군·구).
- **장소 관리**: 이름·설명·시군구 검색, 시·도/시·군·구/분야/출처/좌표 필터, 장소 추가·수정·삭제(2회 클릭 확인), 페이지 넘김(50곳씩).
- **⬇ places-data.js 내보내기**: 현재 목록을 `window.KFTM_PLACES=[...];` 형식으로 원클릭 다운로드 → 정적 배포에 덮어쓰면 즉시 반영. 편집 초안은 `localStorage`에 저장되며 **변경 되돌리기**로 원본 복구.
- **제보 승인함**: `place_reports` 테이블 연동 준비. Supabase 연결 전에는 안내 배너와 빈 상태가 표시되고, 연결 후에는 상태별 조회·승인/반려 버튼이 동작합니다.

## 9. 다음 단계

1. Supabase 프로젝트에서 `schema.sql` 적용 → `SUPABASE_ANON_KEY`를 `config.js`에 반영(토큰 확보 후).
2. `@chilpal78-alt` GitHub 저장소 생성 → GitHub Pages 배포.
3. 네이버 NCP Dynamic Map Key ID 발급 → `NAVER_MAP_CLIENT_ID` 반영.
4. Cloudflare Worker(또는 Supabase Edge Function) 프록시로 네이버 검색·카카오 REST·YouTube Data API 연결 → `NEARBY_API_BASE` 입력.
5. PWA 설치 확인 → TWA(또는 Capacitor)로 Google Play 출시 준비.
