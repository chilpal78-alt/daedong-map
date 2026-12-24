/* 전국 맛·관광 대동여지도 — 클라우드 동기화 어댑터 (window.KFTM_CLOUD)
 *
 * 원칙
 *  - 로그인 없이도 방문 도장·별점·메모는 localStorage에 즉시 저장된다.
 *  - config.js의 SUPABASE_ANON_KEY가 채워진 뒤에만 Supabase와 동기화한다.
 *  - 브라우저에는 anon 키만 쓴다. service_role 키는 절대 넣지 않는다.
 *  - Supabase 익명 로그인(auth/v1/signup)으로 auth.uid()를 얻고,
 *    RLS(user_id = auth.uid())가 걸린 user_stamps만 읽고 쓴다.
 *  - 실패해도 앱 동작은 localStorage만으로 계속된다(조용히 로컬 우선).
 */
(function () {
  'use strict';
  var C = window.KFTM_CONFIG || {};
  var URL = String(C.SUPABASE_URL || '').replace(/\/+$/, '');
  var KEY = String(C.SUPABASE_ANON_KEY || '');
  var SESS_KEY = 'kftm_cloud_session';

  function enabled() { return !!(URL && KEY); }

  function readSession() {
    try {
      var s = JSON.parse(localStorage.getItem(SESS_KEY) || 'null');
      if (s && s.access_token && s.expires_at && s.expires_at > Math.floor(Date.now() / 1000) + 60) return s;
    } catch (e) {}
    return null;
  }
  function writeSession(s) { try { localStorage.setItem(SESS_KEY, JSON.stringify(s)); } catch (e) {} }

  function parseAuth(j) {
    if (!j || !j.access_token) return null;
    var s = {
      access_token: j.access_token,
      refresh_token: j.refresh_token || '',
      expires_at: j.expires_at || (Math.floor(Date.now() / 1000) + (Number(j.expires_in) || 3600)),
      user: j.user || (j.data && j.data.user) || null
    };
    if (!s.user) return null;
    return s;
  }

  var _pending = null;
  function ensureSession() {
    if (!enabled()) return Promise.resolve(null);
    var s = readSession();
    if (s) return Promise.resolve(s);
    if (_pending) return _pending;
    var baseHeaders = { 'apikey': KEY, 'Content-Type': 'application/json' };
    /* 1) 익명 사용자 가입(Supabase Anonymous Sign-ins) → 2) 익명 토큰 grant */
    _pending = fetch(URL + '/auth/v1/signup', {
      method: 'POST', headers: baseHeaders, body: JSON.stringify({ data: {}, gotrue_meta_security: {} })
    }).then(function (r) { return r.json().catch(function () { return null; }); })
      .then(function (j) {
        var s = parseAuth(j);
        if (s) return s;
        return fetch(URL + '/auth/v1/token?grant_type=anonymous', {
          method: 'POST', headers: baseHeaders, body: '{}'
        }).then(function (r2) { return r2.json().catch(function () { return null; }); })
          .then(function (j2) { return parseAuth(j2); });
      })
      .then(function (s) { if (s) writeSession(s); _pending = null; return s; })
      .catch(function () { _pending = null; return null; });
    return _pending;
  }

  function authHeaders(session, extra) {
    var h = { 'apikey': KEY, 'Content-Type': 'application/json' };
    if (session && session.access_token) h['Authorization'] = 'Bearer ' + session.access_token;
    if (extra) for (var k in extra) h[k] = extra[k];
    return h;
  }

  /* 방문 도장·별점·메모 한 건을 user_stamps에 upsert */
  function pushStamp(rec) {
    if (!enabled() || !rec || !rec.place_id) return Promise.resolve({ ok: false, skipped: true });
    return ensureSession().then(function (s) {
      if (!s || !s.user) return { ok: false, error: 'cloud_auth_unavailable' };
      var row = {
        user_id: s.user.id,
        place_id: String(rec.place_id),
        visited: !!rec.visited,
        rating: (rec.rating >= 1 && rec.rating <= 5) ? Number(rec.rating) : null,
        memo: rec.memo ? String(rec.memo).slice(0, 500) : null,
        updated_at: new Date().toISOString()
      };
      return fetch(URL + '/rest/v1/user_stamps?on_conflict=user_id,place_id', {
        method: 'POST',
        headers: authHeaders(s, { 'Prefer': 'resolution=merge-duplicates,return=minimal' }),
        body: JSON.stringify(row)
      }).then(function (r) {
        if (!r.ok) return r.text().then(function (t) { return { ok: false, error: t || ('http_' + r.status) }; });
        return { ok: true };
      });
    }).catch(function (e) { return { ok: false, error: String(e && e.message || e) }; });
  }

  function pullStamps() {
    if (!enabled()) return Promise.resolve({ ok: false, skipped: true, rows: [] });
    return ensureSession().then(function (s) {
      if (!s || !s.user) return { ok: false, error: 'cloud_auth_unavailable', rows: [] };
      return fetch(URL + '/rest/v1/user_stamps?select=place_id,visited,rating,memo,updated_at&order=updated_at.desc', {
        headers: authHeaders(s)
      }).then(function (r) {
        if (!r.ok) return r.text().then(function (t) { return { ok: false, error: t || ('http_' + r.status), rows: [] }; });
        return r.json().then(function (rows) { return { ok: true, rows: Array.isArray(rows) ? rows : [] }; });
      });
    }).catch(function (e) { return { ok: false, error: String(e && e.message || e), rows: [] }; });
  }

  /* 관리자 제보 승인함 (place_reports) — 관리자 세션은 Supabase Auth 로그인 후 사용 */
  function fetchReports(status) {
    if (!enabled()) return Promise.resolve({ ok: false, skipped: true, rows: [] });
    return ensureSession().then(function (s) {
      if (!s || !s.user) return { ok: false, error: 'cloud_auth_unavailable', rows: [] };
      var q = '?select=*&order=created_at.desc' + (status && status !== 'all' ? '&status=eq.' + encodeURIComponent(status) : '');
      return fetch(URL + '/rest/v1/place_reports' + q, { headers: authHeaders(s) })
        .then(function (r) {
          if (!r.ok) return r.text().then(function (t) { return { ok: false, error: t || ('http_' + r.status), rows: [] }; });
          return r.json().then(function (rows) { return { ok: true, rows: Array.isArray(rows) ? rows : [] }; });
        });
    }).catch(function (e) { return { ok: false, error: String(e && e.message || e), rows: [] }; });
  }
  function updateReport(id, status, note) {
    if (!enabled() || !id) return Promise.resolve({ ok: false, skipped: true });
    return ensureSession().then(function (s) {
      if (!s || !s.user) return { ok: false, error: 'cloud_auth_unavailable' };
      return fetch(URL + '/rest/v1/place_reports?id=eq.' + encodeURIComponent(id), {
        method: 'PATCH',
        headers: authHeaders(s, { 'Prefer': 'return=minimal' }),
        body: JSON.stringify({ status: status, admin_note: note || null, reviewed_at: new Date().toISOString() })
      }).then(function (r) { return { ok: r.ok, error: r.ok ? null : ('http_' + r.status) }; });
    }).catch(function (e) { return { ok: false, error: String(e && e.message || e) }; });
  }

  window.KFTM_CLOUD = {
    enabled: enabled,
    ensureSession: ensureSession,
    pushStamp: pushStamp,
    pullStamps: pullStamps,
    fetchReports: fetchReports,
    updateReport: updateReport
  };
})();
