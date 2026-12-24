/* 전국 맛·관광 대동여지도 — 독립 웹 버전 공개 설정
 * 여기에는 브라우저에 내려가도 괜찮은 값만 둡니다. (절대 비밀키·service_role 키 금지)
 * - SUPABASE_ANON_KEY: Supabase 프로젝트 설정 → API → anon/public 키 (RLS로 보호됨)
 * - NAVER_MAP_CLIENT_ID: 네이버 클라우드 플랫폼 → Maps → Dynamic Map → NCP Key ID (ncpKeyId)
 * - NEARBY_API_BASE: '주변' 실시간 검색 프록시 주소 (Cloudflare Worker 또는 Supabase Edge Function)
 *     비워 두면 내장 places-data.js(684곳)로 로컬 반경 검색을 합니다.
 */
window.KFTM_CONFIG = {
  SUPABASE_URL: "https://dlsmnpvhcwwqeytwsukk.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRsc21ucHZoY3d3cWV5dHdzdWtrIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTgwNDM3NTMsImV4cCI6MjExMzYxOTc1M30.nPUL6VBJoo6FjP76v9SrLAdtDW_eEDS3kTCYv_ZjIsU",
  NAVER_MAP_CLIENT_ID: "gva6nxco08",
  NEARBY_API_BASE: "https://dlsmnpvhcwwqeytwsukk.supabase.co/functions/v1/nearby-search",
  APP_VERSION: "web-v1",
  /* 관리자 페이지(admin.html)의 화면 잠금용 PIN. 실제 데이터 보호는 Supabase RLS가 담당합니다. */
  ADMIN_PIN: "1004"
};
