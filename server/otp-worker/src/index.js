// Golaghor OTP server (Cloudflare Worker).
//
// POST /otp/send   {"phone": "+8801712345678"}          -> {"ok": true}
// POST /otp/verify {"phone": "+8801712345678", "code": "123456"}
//                                                        -> {"token": "<Firebase custom token>"}
//
// The app then calls FirebaseAuth.signInWithCustomToken(token). The Firebase
// user is found (or created) by phone number, so a person keeps the same uid
// as with Firebase phone login, and the ID token carries phone_number.
//
// Secrets (wrangler secret put ...): SMS_USER, SMS_PASSWORD, SMS_FROM,
// FIREBASE_SERVICE_ACCOUNT (the whole service-account JSON).
// Optional: TEST_PHONES ("8801700000001,8801700000002") + TEST_CODE: these
// numbers get no SMS and accept TEST_CODE (demo accounts).
// KV binding: OTP.

const CODE_TTL = 300; // a code is valid for 5 minutes
const RESEND_AFTER = 40; // seconds before a new code may be sent
const MAX_TRIES = 5; // wrong codes before the code is thrown away
const MAX_PER_PHONE = 5; // codes per phone per hour
const MAX_PER_IP = 20; // codes per IP address per hour
const HOUR = 3600;
const SMS_URL = 'https://panel.smsbangladesh.com/otp';

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });
const fail = (error, status) => json({ error }, status);
const now = () => Math.floor(Date.now() / 1000);

/** "+8801712345678", "8801712345678" or "01712345678" -> "8801712345678". */
export function normalizePhone(input) {
  let s = String(input ?? '').replace(/[\s-]/g, '');
  if (s.startsWith('+')) s = s.slice(1);
  if (s.startsWith('0')) s = '88' + s;
  return /^8801[3-9]\d{8}$/.test(s) ? s : null;
}

const enc = new TextEncoder();
const b64url = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
const hex = (bytes) =>
  [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');

async function hashCode(salt, code) {
  return hex(await crypto.subtle.digest('SHA-256', enc.encode(`${salt}:${code}`)));
}

/** Same time for equal and unequal strings. */
function sameText(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function newCode() {
  const n = crypto.getRandomValues(new Uint32Array(1))[0] % 1000000;
  return String(n).padStart(6, '0');
}

/** Counts one more use of [key] in the running hour; false when over [max]. */
async function underLimit(kv, key, max) {
  const t = now();
  let c = await kv.get(key, 'json');
  if (!c || c.until <= t) c = { n: 0, until: t + HOUR };
  if (c.n >= max) return false;
  c.n++;
  await kv.put(key, JSON.stringify(c), { expiration: Math.max(c.until, t + 60) });
  return true;
}

function isTestPhone(env, phone) {
  return (
    !!env.TEST_CODE &&
    String(env.TEST_PHONES ?? '')
      .split(',')
      .map((s) => s.trim())
      .includes(phone)
  );
}

async function sendSms(env, phone, code) {
  const u = new URL(SMS_URL);
  u.searchParams.set('user', env.SMS_USER);
  u.searchParams.set('password', env.SMS_PASSWORD);
  if (env.SMS_FROM) u.searchParams.set('from', env.SMS_FROM);
  u.searchParams.set('to', phone);
  u.searchParams.set(
    'text',
    `Your Golaghor code is ${code}. Valid for 5 minutes. Do not share it.`,
  );
  const r = await fetch(u, { method: 'GET' });
  let body = null;
  try {
    body = await r.json();
  } catch (_) {}
  // response_code 100 = sent (API document).
  const ok = r.ok && body && Number(body.success) === 1;
  return {
    ok,
    code: body?.response_code ?? `http ${r.status}`,
    message: String(body?.message ?? ''),
  };
}

/**
 * Self-check for setup problems. Sends no SMS and shows no secret: only
 * whether the SMS login is accepted and whether the Firebase key works.
 */
async function health(env) {
  const out = { sms: 'not_set', firebase: 'not_set' };
  if (env.SMS_USER && env.SMS_PASSWORD) {
    try {
      const u = new URL(SMS_URL.replace(/\/otp$/, '/balance'));
      u.searchParams.set('user', env.SMS_USER);
      u.searchParams.set('password', env.SMS_PASSWORD);
      const r = await fetch(u);
      const j = await r.json().catch(() => null);
      // 110 = balance available, 105 = wrong user / password, 106 = no credit.
      out.sms = j?.response_code ?? `http ${r.status}`;
    } catch (e) {
      out.sms = 'unreachable';
    }
  }
  if (env.FIREBASE_SERVICE_ACCOUNT) {
    let sa = null;
    try {
      sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
    } catch (_) {
      out.firebase = 'key_is_not_json';
    }
    if (sa) {
      try {
        await accessToken(sa);
        out.firebase = 'ok';
      } catch (e) {
        out.firebase = `key_rejected: ${e?.message ?? e}`;
      }
    }
  }
  return json(out);
}

async function send(request, env) {
  const { phone: raw } = await request.json().catch(() => ({}));
  const phone = normalizePhone(raw);
  if (!phone) return fail('invalid_phone', 400);

  const old = await env.OTP.get(`otp:${phone}`, 'json');
  if (old && now() - old.sentAt < RESEND_AFTER) return fail('too_many', 429);

  if (isTestPhone(env, phone)) return json({ ok: true });

  const ip = request.headers.get('cf-connecting-ip') ?? 'unknown';
  if (!(await underLimit(env.OTP, `ip:${ip}`, MAX_PER_IP))) return fail('too_many', 429);
  if (!(await underLimit(env.OTP, `n:${phone}`, MAX_PER_PHONE))) return fail('too_many', 429);

  const code = newCode();
  const salt = hex(crypto.getRandomValues(new Uint8Array(8)));
  const t = now();
  await env.OTP.put(
    `otp:${phone}`,
    JSON.stringify({ hash: await hashCode(salt, code), salt, sentAt: t, exp: t + CODE_TTL, tries: 0 }),
    { expirationTtl: CODE_TTL },
  );

  const sms = await sendSms(env, phone, code);
  if (!sms.ok) {
    await env.OTP.delete(`otp:${phone}`);
    console.log(`sms failed, code ${sms.code} ${sms.message}`);
    return fail('sms_failed', 502);
  }
  return json({ ok: true });
}

async function verify(request, env) {
  const { phone: raw, code: rawCode } = await request.json().catch(() => ({}));
  const phone = normalizePhone(raw);
  const code = String(rawCode ?? '').trim();
  if (!phone) return fail('invalid_phone', 400);
  if (!/^\d{6}$/.test(code)) return fail('invalid_code', 400);

  if (isTestPhone(env, phone)) {
    if (!sameText(code, String(env.TEST_CODE))) return fail('invalid_code', 400);
  } else {
    const key = `otp:${phone}`;
    const rec = await env.OTP.get(key, 'json');
    if (!rec || rec.exp <= now()) return fail('invalid_code', 400);
    if (rec.tries >= MAX_TRIES) {
      await env.OTP.delete(key);
      return fail('too_many', 429);
    }
    if (!sameText(await hashCode(rec.salt, code), rec.hash)) {
      rec.tries++;
      // KV needs the end time at least 60 s ahead; rec.exp is still checked.
      await env.OTP.put(key, JSON.stringify(rec), {
        expiration: Math.max(rec.exp, now() + 60),
      });
      return fail('invalid_code', 400);
    }
    await env.OTP.delete(key); // a code works once
  }

  const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
  const uid = await firebaseUid(sa, `+${phone}`);
  return json({ token: await customToken(sa, uid) });
}

// ---------------- Firebase (service account, no SDK) ----------------

const keys = new Map();
async function signingKey(sa) {
  let k = keys.get(sa.client_email);
  if (!k) {
    const pem = sa.private_key.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
    const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
    k = await crypto.subtle.importKey(
      'pkcs8',
      der,
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['sign'],
    );
    keys.set(sa.client_email, k);
  }
  return k;
}

/** RS256 JWT signed with the service account's key. */
export async function signJwt(sa, claims) {
  const head = b64url(enc.encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  const body = b64url(enc.encode(JSON.stringify(claims)));
  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    await signingKey(sa),
    enc.encode(`${head}.${body}`),
  );
  return `${head}.${body}.${b64url(sig)}`;
}

let access = { token: null, until: 0 };
async function accessToken(sa) {
  const t = now();
  if (access.token && access.until - 60 > t) return access.token;
  const assertion = await signJwt(sa, {
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/cloud-platform',
    aud: 'https://oauth2.googleapis.com/token',
    iat: t,
    exp: t + HOUR,
  });
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  if (!r.ok) throw new Error(`google token ${r.status}`);
  const j = await r.json();
  access = { token: j.access_token, until: t + (j.expires_in ?? HOUR) };
  return access.token;
}

/** The uid of the Firebase user with this phone number; made if missing. */
async function firebaseUid(sa, phoneE164) {
  const base = `https://identitytoolkit.googleapis.com/v1/projects/${sa.project_id}/accounts`;
  const headers = {
    authorization: `Bearer ${await accessToken(sa)}`,
    'content-type': 'application/json',
  };
  const look = await fetch(`${base}:lookup`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ phoneNumber: [phoneE164] }),
  });
  if (!look.ok) throw new Error(`lookup ${look.status}`);
  const found = (await look.json()).users?.[0]?.localId;
  if (found) return found;
  const made = await fetch(base, {
    method: 'POST',
    headers,
    body: JSON.stringify({ phoneNumber: phoneE164 }),
  });
  if (!made.ok) throw new Error(`create ${made.status}`);
  return (await made.json()).localId;
}

function customToken(sa, uid) {
  const t = now();
  return signJwt(sa, {
    iss: sa.client_email,
    sub: sa.client_email,
    aud: 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
    iat: t,
    exp: t + HOUR,
    uid,
  });
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    try {
      if (request.method === 'POST' && pathname === '/otp/send') return await send(request, env);
      if (request.method === 'POST' && pathname === '/otp/verify') return await verify(request, env);
      if (request.method === 'GET' && pathname === '/') return json({ ok: true });
      if (request.method === 'GET' && pathname === '/health') return await health(env);
      return fail('not_found', 404);
    } catch (e) {
      console.log(`error: ${e?.message ?? e}`);
      return fail('server_error', 500);
    }
  },
};
