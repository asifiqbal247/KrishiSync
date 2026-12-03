// node --test test.mjs   (Node 20+, nothing to install)
import assert from 'node:assert/strict';
import { generateKeyPairSync, createVerify } from 'node:crypto';
import { test } from 'node:test';

import worker, { normalizePhone } from './src/index.js';

const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});
const sa = { client_email: 'sa@test.iam', project_id: 'demo', private_key: privateKey };

function kv() {
  const m = new Map();
  return {
    m,
    get: async (k, type) => (m.has(k) ? (type === 'json' ? JSON.parse(m.get(k)) : m.get(k)) : null),
    put: async (k, v) => void m.set(k, v),
    delete: async (k) => void m.delete(k),
  };
}

/** Fake SMS gateway + Google; remembers the SMS text. */
function net({ smsOk = true, existingUid = null } = {}) {
  const calls = { sms: [], created: 0 };
  globalThis.fetch = async (url, init) => {
    const u = new URL(url);
    if (u.host === 'panel.smsbangladesh.com') {
      calls.sms.push(Object.fromEntries(u.searchParams));
      return Response.json(
        smsOk ? { success: 1, response_code: 100 } : { success: 0, response_code: 106 },
      );
    }
    if (u.host === 'oauth2.googleapis.com') {
      return Response.json({ access_token: 'at', expires_in: 3600 });
    }
    if (u.pathname.endsWith('accounts:lookup')) {
      return Response.json(existingUid ? { users: [{ localId: existingUid }] } : {});
    }
    if (u.pathname.endsWith('/accounts')) {
      calls.created++;
      assert.equal(JSON.parse(init.body).phoneNumber, '+8801712345678');
      return Response.json({ localId: 'new-uid' });
    }
    throw new Error(`unexpected ${url}`);
  };
  return calls;
}

const env = (extra = {}) => ({
  OTP: kv(),
  SMS_USER: 'u',
  SMS_PASSWORD: 'p',
  SMS_FROM: 'GOLAGHOR',
  FIREBASE_SERVICE_ACCOUNT: JSON.stringify(sa),
  ...extra,
});
const post = (path, body) =>
  new Request(`https://x${path}`, {
    method: 'POST',
    headers: { 'cf-connecting-ip': '1.2.3.4' },
    body: JSON.stringify(body),
  });
const call = async (e, path, body) => {
  const r = await worker.fetch(post(path, body), e);
  return [r.status, await r.json()];
};
const codeIn = (calls) => /code is (\d{6})/.exec(calls.sms.at(-1).text)[1];

test('phone formats', () => {
  for (const p of ['+8801712345678', '8801712345678', '01712345678', '01712-345678']) {
    assert.equal(normalizePhone(p), '8801712345678');
  }
  for (const p of ['', '0171234567', '+8801212345678', '+14155550100', null]) {
    assert.equal(normalizePhone(p), null);
  }
});

test('send then verify gives a valid Firebase custom token', async () => {
  const calls = net({ existingUid: 'old-uid' });
  const e = env();
  assert.deepEqual(await call(e, '/otp/send', { phone: '+8801712345678' }), [200, { ok: true }]);
  assert.equal(calls.sms[0].to, '8801712345678');
  assert.equal(calls.sms[0].from, 'GOLAGHOR');
  // The code itself is not stored.
  assert.ok(!e.OTP.m.get('otp:8801712345678').includes(codeIn(calls)));

  const [status, body] = await call(e, '/otp/verify', {
    phone: '01712345678',
    code: codeIn(calls),
  });
  assert.equal(status, 200);
  const [h, p, s] = body.token.split('.');
  const claims = JSON.parse(Buffer.from(p, 'base64url'));
  assert.equal(claims.uid, 'old-uid'); // existing account keeps its uid
  assert.equal(claims.iss, sa.client_email);
  assert.equal(claims.sub, sa.client_email);
  assert.match(claims.aud, /IdentityToolkit$/);
  assert.ok(
    createVerify('RSA-SHA256').update(`${h}.${p}`).verify(publicKey, Buffer.from(s, 'base64url')),
  );
  assert.equal(calls.created, 0);

  // A code works once.
  const again = await call(e, '/otp/verify', { phone: '01712345678', code: codeIn(calls) });
  assert.deepEqual(again, [400, { error: 'invalid_code' }]);
});

test('a new phone number gets a new Firebase user', async () => {
  const calls = net();
  const e = env();
  await call(e, '/otp/send', { phone: '01712345678' });
  const [, body] = await call(e, '/otp/verify', { phone: '01712345678', code: codeIn(calls) });
  assert.equal(JSON.parse(Buffer.from(body.token.split('.')[1], 'base64url')).uid, 'new-uid');
  assert.equal(calls.created, 1);
});

test('wrong codes: 5 tries, then the code is thrown away', async () => {
  const calls = net();
  const e = env();
  await call(e, '/otp/send', { phone: '01712345678' });
  const good = codeIn(calls);
  const bad = good === '000000' ? '000001' : '000000';
  for (let i = 0; i < 5; i++) {
    assert.deepEqual(await call(e, '/otp/verify', { phone: '01712345678', code: bad }), [
      400,
      { error: 'invalid_code' },
    ]);
  }
  assert.deepEqual(await call(e, '/otp/verify', { phone: '01712345678', code: good }), [
    429,
    { error: 'too_many' },
  ]);
  assert.deepEqual(await call(e, '/otp/verify', { phone: '01712345678', code: good }), [
    400,
    { error: 'invalid_code' },
  ]);
});

test('limits: quick resend, bad phone, expired code, 5 per hour', async () => {
  const calls = net();
  const e = env();
  assert.deepEqual(await call(e, '/otp/send', { phone: '12345' }), [400, { error: 'invalid_phone' }]);
  await call(e, '/otp/send', { phone: '01712345678' });
  assert.deepEqual(await call(e, '/otp/send', { phone: '01712345678' }), [429, { error: 'too_many' }]);
  assert.equal(calls.sms.length, 1);

  // Expired.
  const rec = JSON.parse(e.OTP.m.get('otp:8801712345678'));
  e.OTP.m.set('otp:8801712345678', JSON.stringify({ ...rec, exp: 1, sentAt: 1 }));
  assert.deepEqual(await call(e, '/otp/verify', { phone: '01712345678', code: codeIn(calls) }), [
    400,
    { error: 'invalid_code' },
  ]);

  // 5 codes per hour per phone (1 sent above).
  for (let i = 0; i < 4; i++) {
    e.OTP.m.delete('otp:8801712345678');
    assert.equal((await call(e, '/otp/send', { phone: '01712345678' }))[0], 200);
  }
  e.OTP.m.delete('otp:8801712345678');
  assert.deepEqual(await call(e, '/otp/send', { phone: '01712345678' }), [429, { error: 'too_many' }]);
  assert.equal(calls.sms.length, 5);
});

test('gateway failure is reported and no code is kept', async () => {
  net({ smsOk: false });
  const e = env();
  assert.deepEqual(await call(e, '/otp/send', { phone: '01712345678' }), [502, { error: 'sms_failed' }]);
  assert.equal(e.OTP.m.has('otp:8801712345678'), false);
});

test('demo numbers: no SMS, fixed code', async () => {
  const calls = net({ existingUid: 'demo-uid' });
  const e = env({ TEST_PHONES: '8801700000001, 8801700000002', TEST_CODE: '123456' });
  assert.deepEqual(await call(e, '/otp/send', { phone: '01700000001' }), [200, { ok: true }]);
  assert.equal(calls.sms.length, 0);
  assert.equal((await call(e, '/otp/verify', { phone: '01700000001', code: '654321' }))[0], 400);
  assert.equal((await call(e, '/otp/verify', { phone: '01700000001', code: '123456' }))[0], 200);
});
