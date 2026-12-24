-- ============================================================================
-- 전국 맛·관광 대동여지도 — Supabase PostgreSQL 스키마
-- 프로젝트: https://dlsmnpvhcwwqeytwsukk.supabase.co  (ref: dlsmnpvhcwwqeytwsukk)
-- 전용 계정: GitHub @chilpal78-alt  — 기존 골프장 계정·저장소와 완전 분리
--
-- 실행 방법: Supabase 대시보드 → SQL Editor → 이 파일 전체 붙여넣기 → Run
-- 주의: 이 프로젝트(대동여지도 전용)에서만 실행하세요.
-- ============================================================================

create extension if not exists pgcrypto;

-- ── 공용 함수: updated_at 자동 갱신 ─────────────────────────────────────────
create or replace function public.kftm_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ── 1. places : 공용 장소 DB ────────────────────────────────────────────────
-- 앱의 places-data.js 항목(i,c,k,n,d,pr,lat,lng,g,src,ch)과 1:1로 맞춘 컬럼.
-- 읽기는 누구나(active만), 쓰기는 service_role(관리자·수집기)만.
create table if not exists public.places (
  id              text primary key,                       -- 예: 'p001'
  sig_code        text not null,                          -- 행정구역 코드(시·군·구) 예: '41135'
  category        text not null check (category in ('meal','tour','market','stay')),
  cuisine         text,                                   -- 세부 음식: korean/chinese/japanese/western/meat/noodle/cafe
  name            text not null,
  description     text,
  address         text,
  lat             double precision,
  lng             double precision,
  price           text,                                   -- 예: '₩ 저렴', '무료', '1~1.5만원'
  value_flag      boolean not null default false,         -- 가성비(g:1)
  source_naver    boolean not null default false,
  source_youtube  boolean not null default false,
  youtube_channels text,                                  -- 예: '먹을텐데 · 하이갱스'
  rating          numeric(2,1) check (rating is null or (rating >= 0 and rating <= 5)),
  review_count    integer check (review_count is null or review_count >= 0),
  hours           text,
  status          text not null default 'active' check (status in ('active','hidden','closed')),
  updated_at      timestamptz not null default now()
);

create index if not exists places_sig_code_idx  on public.places (sig_code);
create index if not exists places_category_idx  on public.places (category);
create index if not exists places_status_idx    on public.places (status);
create index if not exists places_coords_idx    on public.places (lat, lng);

drop trigger if exists places_touch_updated_at on public.places;
create trigger places_touch_updated_at
  before update on public.places
  for each row execute function public.kftm_touch_updated_at();

alter table public.places enable row level security;

drop policy if exists places_public_read on public.places;
create policy places_public_read
  on public.places for select
  to anon, authenticated
  using (status = 'active');

-- 관리자 쓰기 정책(선택): Supabase Auth 사용자의 app_metadata.role = 'admin' 인 계정
drop policy if exists places_admin_write on public.places;
create policy places_admin_write
  on public.places for all
  to authenticated
  using ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  with check ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

revoke insert, update, delete on public.places from anon;
grant select on public.places to anon, authenticated;
grant insert, update, delete on public.places to authenticated, service_role;

-- ── 2. user_stamps : 사용자별 방문 도장·별점·메모 (RLS 적용) ─────────────────
-- Supabase 익명 로그인(Anonymous Sign-ins)을 켜면 auth.uid()가 생긴다.
-- 브라우저는 anon 키 + 로그인 토큰으로 자기 행만 읽고 쓴다.
create table if not exists public.user_stamps (
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  place_id    text not null,
  visited     boolean not null default false,
  rating      smallint check (rating is null or (rating >= 1 and rating <= 5)),
  memo        text check (memo is null or char_length(memo) <= 500),
  updated_at  timestamptz not null default now(),
  primary key (user_id, place_id)
);

create index if not exists user_stamps_place_idx on public.user_stamps (place_id);

drop trigger if exists user_stamps_touch_updated_at on public.user_stamps;
create trigger user_stamps_touch_updated_at
  before update on public.user_stamps
  for each row execute function public.kftm_touch_updated_at();

alter table public.user_stamps enable row level security;

drop policy if exists user_stamps_select_own on public.user_stamps;
create policy user_stamps_select_own
  on public.user_stamps for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists user_stamps_insert_own on public.user_stamps;
create policy user_stamps_insert_own
  on public.user_stamps for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists user_stamps_update_own on public.user_stamps;
create policy user_stamps_update_own
  on public.user_stamps for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists user_stamps_delete_own on public.user_stamps;
create policy user_stamps_delete_own
  on public.user_stamps for delete
  to authenticated
  using (auth.uid() = user_id);

revoke all on public.user_stamps from anon;
grant select, insert, update, delete on public.user_stamps to authenticated;

-- ── 3. place_reports : 사용자 맛집 제보·폐업 신고 (RLS 적용) ────────────────
create table if not exists public.place_reports (
  id             uuid primary key default gen_random_uuid(),
  place_id       text,                                     -- 기존 장소 id(선택)
  place_name     text,
  report_type    text not null default 'new'
                 check (report_type in ('new','closed','wrong','info')),
  message        text not null check (char_length(message) between 1 and 1000),
  payload        jsonb,                                    -- 추가 정보(사진 URL, 좌표, 제안 필드 등)
  user_id        uuid default auth.uid() references auth.users(id) on delete set null,
  reporter_name  text,
  reporter_email text,
  status         text not null default 'pending'
                 check (status in ('pending','approved','rejected')),
  admin_note     text,
  created_at     timestamptz not null default now(),
  reviewed_at    timestamptz
);

create index if not exists place_reports_status_idx on public.place_reports (status, created_at desc);
create index if not exists place_reports_place_idx  on public.place_reports (place_id);

alter table public.place_reports enable row level security;

-- 누구나(익명 포함) 제보를 넣을 수 있다. 단, 처음 상태는 pending만 허용.
drop policy if exists place_reports_insert_any on public.place_reports;
create policy place_reports_insert_any
  on public.place_reports for insert
  to anon, authenticated
  with check (status = 'pending');

-- 자기 제보 또는 관리자(app_metadata.role = 'admin')만 읽기
drop policy if exists place_reports_select_own_or_admin on public.place_reports;
create policy place_reports_select_own_or_admin
  on public.place_reports for select
  to authenticated
  using (
    user_id = auth.uid()
    or (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
  );

-- 관리자만 승인·반려 처리
drop policy if exists place_reports_admin_update on public.place_reports;
create policy place_reports_admin_update
  on public.place_reports for update
  to authenticated
  using ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  with check ((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

revoke all on public.place_reports from anon;
grant insert on public.place_reports to anon, authenticated;
grant select, update on public.place_reports to authenticated;
grant all on public.place_reports to service_role;

-- ── 4. api_cache : '주변' 실시간 네이버·카카오·유튜브 검색 캐시 ──────────────
-- Edge Function / Cloudflare Worker 프록시가 service_role로만 읽고 쓴다.
create table if not exists public.api_cache (
  cache_key   text primary key,                            -- 예: 'naver:nearby:성남:맛집'
  provider    text not null check (provider in ('naver','kakao','youtube','google','weather','other')),
  payload     jsonb not null,
  expires_at  timestamptz not null,
  created_at  timestamptz not null default now()
);

create index if not exists api_cache_expires_idx on public.api_cache (expires_at);

alter table public.api_cache enable row level security;
-- 공개 정책 없음: anon/authenticated 접근 차단, service_role(RLS 우회)만 사용.
revoke all on public.api_cache from anon, authenticated;

-- ── 5. app_meta : 버전·마지막 빌드 시각 등 앱 메타 ──────────────────────────
create table if not exists public.app_meta (
  key        text primary key,
  value      jsonb not null,
  updated_at timestamptz not null default now()
);

drop trigger if exists app_meta_touch_updated_at on public.app_meta;
create trigger app_meta_touch_updated_at
  before update on public.app_meta
  for each row execute function public.kftm_touch_updated_at();

alter table public.app_meta enable row level security;

drop policy if exists app_meta_public_read on public.app_meta;
create policy app_meta_public_read
  on public.app_meta for select
  to anon, authenticated
  using (true);

revoke insert, update, delete on public.app_meta from anon;
grant select on public.app_meta to anon, authenticated;
grant all on public.app_meta to service_role;

-- ── 초기 메타 값 ────────────────────────────────────────────────────────────
insert into public.app_meta (key, value) values
  ('app_version', to_jsonb('web-v1'::text)),
  ('schema_version', to_jsonb(1)),
  ('places_source', to_jsonb('places-data.js (684곳 · 2026-12-24 v27 기준)'::text)),
  ('build_at', to_jsonb(now()))
on conflict (key) do nothing;

-- ── 참고 ────────────────────────────────────────────────────────────────────
-- 1) 익명 로그인: Supabase 대시보드 → Authentication → Sign In / Providers →
--    "Allow anonymous sign-ins" 를 켜면 cloud.js의 익명 세션이 동작합니다.
-- 2) places 데이터 적재는 관리자 페이지(admin.html)에서 places-data.js를 내보낸 뒤
--    별도 스크립트/Edge Function(service_role)으로 upsert 하는 것을 권장합니다.
--    (브라우저에 service_role 키를 절대 넣지 않습니다.)
-- 3) 관리자 계정: Authentication → Users 에서 관리자 계정을 만들고
--    user metadata(app_metadata).role = 'admin' 으로 지정하면 RLS 관리자 정책이 열립니다.
